export const HttpMethod = { GET: "GET" } as const;

export type HttpMethod = (typeof HttpMethod)[keyof typeof HttpMethod];
