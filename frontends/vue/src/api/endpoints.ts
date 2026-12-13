import { Permission } from "../auth/permissions";
import { HttpMethod } from "./http-method";

export interface Endpoint {
  title: string;
  path: `/api/${string}`;
  method: HttpMethod;
  auth: boolean;
  permission?: Permission;
}
export const endpoints = {
  public: {
    title: "Public",
    method: HttpMethod.GET,
    path: "/api/messages/public",
    auth: false,
  },
  protected: {
    title: "Protected",
    method: HttpMethod.GET,
    path: "/api/messages/protected",
    auth: true,
  },
  customer: {
    title: "Customer",
    method: HttpMethod.GET,
    path: "/api/messages/protected/customer",
    auth: true,
    permission: Permission.READ_CUSTOMER,
  },
  admin: {
    title: "Administration",
    method: HttpMethod.GET,
    path: "/api/messages/admin",
    auth: true,
    permission: Permission.READ_ADMIN_MESSAGES,
  },
} as const satisfies Record<string, Endpoint>;

export const infoEndpoint = {
  method: HttpMethod.GET,
  path: "/api/info",
  auth: false,
} as const;
