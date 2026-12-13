export const Permission = {
  READ_CUSTOMER: "read:customer",
  READ_ADMIN_MESSAGES: "read:admin-messages",
} as const;

export type Permission = (typeof Permission)[keyof typeof Permission];
