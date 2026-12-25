#include <metal_stdlib>
using namespace metal;

// Quaternions as (x, y, z, w), like simd_quatf's vector; the splat file stores its rotations w first.
struct DualQuat {
    float4 real;
    float4 dual;
};

static float4 multiply(float4 a, float4 b) {
    return float4(a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz));
}

/// Writes every splat's moving part in `out` from its rest pose in `rest`, 8 floats each: center, a pad, rotation
/// (w first, as the splat file stores it). The center and rotation follow the blend of its four bones; scale, opacity
/// and color sit in a buffer of their own that never changes. `skin` holds per splat four bone indices, then four
/// weights out of 255.
kernel void skinSplats(device const float *rest [[buffer(0)]],
                       device const uchar4 *skin [[buffer(1)]],
                       constant DualQuat *bones [[buffer(2)]],
                       device float *out [[buffer(3)]],
                       constant uint &count [[buffer(4)]],
                       uint i [[thread_position_in_grid]]) {
    if (i >= count) return;
    uchar4 index = skin[2 * i];
    float4 weight = float4(skin[2 * i + 1]) / 255;
    float4 first = bones[index.x].real;
    float4 real = 0;
    float4 dual = 0;
    for (int k = 0; k < 4; k++) {
        DualQuat bone = bones[index[k]];
        // Antipodal quaternions are the same turn; blending one against the other would cancel it.
        float w = dot(bone.real, first) < 0 ? -weight[k] : weight[k];
        real += w * bone.real;
        dual += w * bone.dual;
    }
    float n = length(real);
    real /= n;
    dual /= n;
    float3 t = 2 * multiply(dual, float4(-real.xyz, real.w)).xyz;

    device const float *r = rest + 8 * i;
    device float *o = out + 8 * i;
    float3 p = float3(r[0], r[1], r[2]);
    p += 2 * cross(real.xyz, cross(real.xyz, p) + real.w * p) + t;
    float4 q = multiply(real, float4(r[5], r[6], r[7], r[4]));
    o[0] = p.x;
    o[1] = p.y;
    o[2] = p.z;
    o[3] = 0;
    o[4] = q.w;
    o[5] = q.x;
    o[6] = q.y;
    o[7] = q.z;
}

// MARK: - Splats bound to the triangles of a mesh (SplatBinding; night/fur/bindfile.py)

// How far a triangle's stretch carries its splats. Their place and turn follow the stretch within bindfile.py's
// STRETCH_LIMITS; their size only within SHAPE_STRETCH, since a fold that stretches skin twice over swells the fur on
// it (a stepping forepaw) far more than fur swells. The fur is trained with the same limits.
constant float2 PLACE_STRETCH = float2(0.5, 2.0);
constant float2 SHAPE_STRETCH = float2(0.85, 1.2);

/// The blend of a skin row's four bones as a rotation `real` and a translation `t`.
static void blendBones(uchar4 index, float4 weight, constant DualQuat *bones, thread float4 &real, thread float3 &t) {
    float4 first = bones[index.x].real;
    float4 dual = 0;
    real = 0;
    for (int k = 0; k < 4; k++) {
        DualQuat bone = bones[index[k]];
        float w = dot(bone.real, first) < 0 ? -weight[k] : weight[k];
        real += w * bone.real;
        dual += w * bone.dual;
    }
    float n = length(real);
    real /= n;
    dual /= n;
    t = 2 * multiply(dual, float4(-real.xyz, real.w)).xyz;
}

static float3 turn(float4 q, float3 p) {
    return p + 2 * cross(q.xyz, cross(q.xyz, p) + q.w * p);
}

/// Every mesh vertex, 4 floats each, posed by its four bones as the splats are without a binding. Before skinning, each
/// rest vertex moves by its `shapes` pose-space offsets (`SplatCorrectives`, `shapes` per vertex) times their weights.
kernel void skinMeshVertices(device const float4 *rest [[buffer(0)]],
                             device const uchar4 *skin [[buffer(1)]],
                             constant DualQuat *bones [[buffer(2)]],
                             device float4 *posed [[buffer(3)]],
                             constant uint &count [[buffer(4)]],
                             device const float4 *offsets [[buffer(5)]],
                             constant float *weights [[buffer(6)]],
                             constant uint &shapes [[buffer(7)]],
                             uint i [[thread_position_in_grid]]) {
    if (i >= count) return;
    float3 p = rest[i].xyz;
    for (uint k = 0; k < shapes; k++) {
        if (weights[k] != 0) p += weights[k] * offsets[shapes * i + k].xyz;
    }
    float4 real;
    float3 t;
    blendBones(skin[2 * i], float4(skin[2 * i + 1]) / 255, bones, real, t);
    posed[i] = float4(turn(real, p) + t, 0);
}

/// One Jacobi rotation of the symmetric `a` zeroing its (p, q) entry, `v` gathering the rotations. The indices are
/// template constants, so the matrices stay in registers.
template <int p, int q>
static void jacobiRotate(thread float3x3 &a, thread float3x3 &v) {
    constexpr int r = 3 - p - q;
    float apq = a[q][p];
    if (abs(apq) < 1e-30) return;
    float theta = (a[q][q] - a[p][p]) / (2 * apq);
    float t = (theta >= 0 ? 1 : -1) / (abs(theta) + sqrt(theta * theta + 1));
    float c = rsqrt(t * t + 1);
    float s = t * c;
    a[p][p] -= t * apq;
    a[q][q] += t * apq;
    a[q][p] = 0;
    a[p][q] = 0;
    float arp = a[p][r], arq = a[q][r];
    a[p][r] = a[r][p] = c * arp - s * arq;
    a[q][r] = a[r][q] = s * arp + c * arq;
    float3 vp = v[p], vq = v[q];
    v[p] = c * vp - s * vq;
    v[q] = s * vp + c * vq;
}

/// Eigenvalues and eigenvectors (columns of `v`) of the symmetric `a`, by cyclic Jacobi rotations. Three sweeps bring
/// a 3×3 near enough float precision (tools/cat-motion/bind_check.py).
static void symmetricEigen(float3x3 a, thread float3 &values, thread float3x3 &v) {
    v = float3x3(1);
    for (int sweep = 0; sweep < 3; sweep++) {
        jacobiRotate<0, 1>(a, v);
        jacobiRotate<0, 2>(a, v);
        jacobiRotate<1, 2>(a, v);
    }
    values = float3(a[0][0], a[1][1], a[2][2]);
}

/// Swaps eigenpairs b and b + 1 where b's value is the smaller.
template <int b>
static void orderPair(thread float3 &values, thread float3x3 &v) {
    if (values[b] >= values[b + 1]) return;
    float x = values[b];
    values[b] = values[b + 1];
    values[b + 1] = x;
    float3 y = v[b];
    v[b] = v[b + 1];
    v[b + 1] = y;
}

/// Per triangle, 16 floats: S·frame (columns), the rest normal turned by R, the normal offset's scale s·∛|det D|, and 1
/// where the triangle is barely stretched (each σ within 1% of 1); for F = E_posed·E_rest⁻¹ = U·Σ·Vᵀ made proper,
/// R = U·Vᵀ, D = U·clamp(Σ, PLACE_STRETCH)·Vᵀ and S = U·clamp(Σ, SHAPE_STRETCH)·Vᵀ.
kernel void deformTriangles(device const float4 *posed [[buffer(0)]],
                            device const uint4 *triangles [[buffer(1)]],
                            device const float *rest [[buffer(2)]],
                            device float *deformed [[buffer(3)]],
                            constant uint &count [[buffer(4)]],
                            uint i [[thread_position_in_grid]]) {
    if (i >= count) return;
    uint4 corners = triangles[i];
    float3 v0 = posed[corners.x].xyz;
    float3 e1 = posed[corners.y].xyz - v0;
    float3 e2 = posed[corners.z].xyz - v0;
    float3 c = cross(e1, e2);
    float doubleArea = max(length(c), 1e-12);
    float3 n = c / doubleArea;
    float3x3 edges = float3x3(e1, e2, n * sqrt(doubleArea));
    device const float *r = rest + 20 * i;
    float3x3 restInverse = float3x3(float3(r[0], r[1], r[2]), float3(r[3], r[4], r[5]), float3(r[6], r[7], r[8]));
    float3x3 restFrame = float3x3(float3(r[9], r[10], r[11]), float3(r[12], r[13], r[14]), float3(r[15], r[16], r[17]));
    float3 restNormal = restFrame[2];
    float restSize = r[18];
    float3x3 f = edges * restInverse;

    float3 values;
    float3x3 v;
    symmetricEigen(transpose(f) * f, values, v);
    // Largest first, so the third axis, the one made proper below, is the least stretched.
    orderPair<0>(values, v);
    orderPair<1>(values, v);
    orderPair<0>(values, v);
    float3 sigma = sqrt(max(values, 0));
    float3 u0 = sigma.x > 1e-9 ? f * v[0] / sigma.x : float3(1, 0, 0);
    float3 u1 = sigma.y > 1e-9 ? f * v[1] / sigma.y : float3(0, 1, 0);
    u1 = normalize(u1 - dot(u1, u0) * u0);
    float3 u2 = cross(u0, u1);
    if (determinant(v) < 0) u2 = -u2;
    float3x3 u = float3x3(u0, u1, u2);
    float3 placed = clamp(sigma, PLACE_STRETCH.x, PLACE_STRETCH.y);
    float3x3 d = all(sigma == placed) ? f : u * float3x3(float3(placed.x, 0, 0), float3(0, placed.y, 0), float3(0, 0, placed.z)) * transpose(v);
    float3 normal = u * transpose(v) * restNormal;
    float thickness = restSize * pow(abs(determinant(d)), 1.0 / 3);
    // The splats' shape takes the stretch only within SHAPE_STRETCH; the turn U·Vᵀ is the same.
    float3 shaped = clamp(sigma, SHAPE_STRETCH.x, SHAPE_STRETCH.y);
    float3x3 shape = all(sigma == shaped) ? f : u * float3x3(float3(shaped.x, 0, 0), float3(0, shaped.y, 0), float3(0, 0, shaped.z)) * transpose(v);

    // D with the rest frame folded in, which is all a splat needs of either.
    float3x3 framed = shape * restFrame;
    device float *o = deformed + 16 * i;
    for (int col = 0; col < 3; col++) {
        for (int row = 0; row < 3; row++) o[3 * col + row] = framed[col][row];
    }
    o[9] = normal.x;
    o[10] = normal.y;
    o[11] = normal.z;
    o[12] = thickness;
    // Barely stretched, D is near enough a turn that its splats need no taking apart (skinBoundSplats).
    o[13] = all(abs(sigma - 1) < 0.01) ? 1 : 0;
}

static float3x3 rotationMatrix(float4 q) {
    float x = q.x, y = q.y, z = q.z, w = q.w;
    return float3x3(float3(1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y)),
                    float3(2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x)),
                    float3(2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y)));
}

/// (x, y, z, w) of a rotation matrix, by whichever of its four forms is best conditioned.
static float4 rotationQuat(float3x3 m) {
    float trace = m[0][0] + m[1][1] + m[2][2];
    float4 q;
    if (trace > 0) {
        float s = 2 * sqrt(1 + trace);
        q = float4(m[1][2] - m[2][1], m[2][0] - m[0][2], m[0][1] - m[1][0], 0.25 * s * s) / s;
    } else if (m[0][0] > m[1][1] && m[0][0] > m[2][2]) {
        float s = 2 * sqrt(1 + m[0][0] - m[1][1] - m[2][2]);
        q = float4(0.25 * s * s, m[1][0] + m[0][1], m[2][0] + m[0][2], m[1][2] - m[2][1]) / s;
    } else if (m[1][1] > m[2][2]) {
        float s = 2 * sqrt(1 + m[1][1] - m[0][0] - m[2][2]);
        q = float4(m[1][0] + m[0][1], 0.25 * s * s, m[2][1] + m[1][2], m[2][0] - m[0][2]) / s;
    } else {
        float s = 2 * sqrt(1 + m[2][2] - m[0][0] - m[1][1]);
        q = float4(m[2][0] + m[0][2], m[2][1] + m[1][2], 0.25 * s * s, m[0][1] - m[1][0]) / s;
    }
    return normalize(q);
}

/// Every splat's moving part in `out`, 12 floats each: center, a pad, log scale, a pad, rotation (w first). A splat on a
/// triangle sits at its barycentric point plus its offset along the turned normal; its axes A = D·frame·rot·exp(scale)
/// give its covariance A·Aᵀ, whose eigenvectors are its turn and the roots of whose eigenvalues its scale, so a shear
/// of the triangle shapes it exactly. A splat above the floor whose 3σ edge reaches under it is pressed along y until it
/// doesn't, to a fifth at most. One on no triangle follows its skin row from `rest`, laid out as `out`.
kernel void skinBoundSplats(device const uint *records [[buffer(0)]],
                            device const uint4 *triangles [[buffer(1)]],
                            device const float4 *posed [[buffer(2)]],
                            device const float *deformed [[buffer(3)]],
                            device const float *rest [[buffer(5)]],
                            device const uchar4 *skin [[buffer(6)]],
                            constant DualQuat *bones [[buffer(7)]],
                            device float *out [[buffer(8)]],
                            constant uint &count [[buffer(9)]],
                            uint i [[thread_position_in_grid]]) {
    if (i >= count) return;
    device const uint *record = records + 12 * i;
    device float *o = out + 12 * i;
    uint triangle = record[0];
    if (triangle == 0xFFFFFFFF) {
        float4 real;
        float3 t;
        blendBones(skin[2 * i], float4(skin[2 * i + 1]) / 255, bones, real, t);
        device const float *s = rest + 12 * i;
        float3 p = turn(real, float3(s[0], s[1], s[2])) + t;
        float4 q = multiply(real, float4(s[9], s[10], s[11], s[8]));
        o[0] = p.x; o[1] = p.y; o[2] = p.z; o[3] = 0;
        o[4] = s[4]; o[5] = s[5]; o[6] = s[6]; o[7] = 0;
        o[8] = q.w; o[9] = q.x; o[10] = q.y; o[11] = q.z;
        return;
    }
    float u = as_type<float>(record[1]);
    float v = as_type<float>(record[2]);
    float offset = as_type<float>(record[3]);
    float4 local = float4(as_type<float>(record[5]), as_type<float>(record[6]), as_type<float>(record[7]),
                          as_type<float>(record[4]));
    float3 logScale = float3(as_type<float>(record[8]), as_type<float>(record[9]), as_type<float>(record[10]));

    uint4 corners = triangles[triangle];
    float3 onSurface = (1 - u - v) * posed[corners.x].xyz + u * posed[corners.y].xyz + v * posed[corners.z].xyz;
    device const float *d = deformed + 16 * triangle;
    float3x3 framed = float3x3(float3(d[0], d[1], d[2]), float3(d[3], d[4], d[5]), float3(d[6], d[7], d[8]));
    float3 center = onSurface + offset * d[12] * float3(d[9], d[10], d[11]);
    float3x3 turned = framed * rotationMatrix(normalize(local));
    // Model space has her floor at y = 0, under her paws wherever the room sets her down.
    bool nearFloor = center.y - 3 * exp(max(logScale.x, max(logScale.y, logScale.z))) * 2 < 0;
    if (d[13] > 0.5 && !nearFloor) {
        // On a triangle that only turned, the splat turns with it and keeps its size.
        float3 a0 = normalize(turned[0]);
        float3 a1 = normalize(turned[1] - dot(turned[1], a0) * a0);
        float4 q = rotationQuat(float3x3(a0, a1, cross(a0, a1)));
        o[0] = center.x; o[1] = center.y; o[2] = center.z; o[3] = 0;
        o[4] = logScale.x; o[5] = logScale.y; o[6] = logScale.z; o[7] = 0;
        o[8] = q.w; o[9] = q.x; o[10] = q.y; o[11] = q.z;
        return;
    }
    float3 size = exp(logScale);
    float3x3 axes = turned * float3x3(float3(size.x, 0, 0), float3(0, size.y, 0), float3(0, 0, size.z));
    // In units of the splat's own largest axis, so its smallest variance stays well inside float range.
    float unit = max(size.x, max(size.y, size.z));
    float3x3 scaled = axes * (1 / unit);
    float3x3 covariance = scaled * transpose(scaled);
    // A soft edge reaching under the floor is pressed flat along y instead, as a splat lying on it would be.
    float sigmaY = sqrt(covariance[1][1]) * unit;
    if (center.y > 0 && center.y - 3 * sigmaY < 0) {
        float press = clamp(center.y / (3 * sigmaY), 0.2, 1.0);
        covariance[0][1] *= press;
        covariance[1][0] *= press;
        covariance[2][1] *= press;
        covariance[1][2] *= press;
        covariance[1][1] *= press * press;
    }
    float3 values;
    float3x3 turn;
    symmetricEigen(covariance, values, turn);
    if (determinant(turn) < 0) turn[2] = -turn[2];
    float4 q = rotationQuat(turn);
    float3 scale = log(unit) + 0.5 * log(max(values, 1e-24));
    o[0] = center.x; o[1] = center.y; o[2] = center.z; o[3] = 0;
    o[4] = scale.x; o[5] = scale.y; o[6] = scale.z; o[7] = 0;
    o[8] = q.w; o[9] = q.x; o[10] = q.y; o[11] = q.z;
}
