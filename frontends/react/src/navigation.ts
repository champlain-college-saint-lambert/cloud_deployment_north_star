import { Permission } from "./auth/permissions";

export const navigation = [
  ["/", "Home"],
  ["/public", "Public"],
  ["/protected", "Protected", true],
  ["/customer", "Customer", Permission.READ_CUSTOMER],
  ["/admin", "Administration", Permission.READ_ADMIN_MESSAGES],
  ["/profile", "Profile", true],
  ["/playground", "API Playground"],
] as const;
