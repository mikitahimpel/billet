/** Compiles only when everything the Worker's builder returns decodes with the page's Schema: a
 * field the page reads that the server stopped sending, or one it types differently, fails the
 * typecheck. The page's Schema may leave out fields it doesn't show. */
export type Decodes<Server extends Decoded, Decoded> = Server;
