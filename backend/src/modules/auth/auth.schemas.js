const { z } = require('zod');
const { SELECTABLE_ROLES } = require('../users/user.constants');
const { normalizePhone } = require('../../utils/phone');

const phone = z.string().transform((value, ctx) => {
  const normalized = normalizePhone(value);
  if (!normalized) {
    ctx.addIssue({ code: 'custom', message: 'Enter a valid Sri Lankan mobile number' });
    return z.NEVER;
  }
  return normalized;
});

// bcrypt only uses the first 72 bytes, so longer passwords are rejected rather than truncated.
const newPassword = z
  .string()
  .min(8, 'Password must be at least 8 characters')
  .refine((value) => Buffer.byteLength(value) <= 72, 'Password must be at most 72 bytes')
  .refine((value) => /\p{L}/u.test(value) && /\d/.test(value), {
    message: 'Password must contain a letter and a number',
  });

const fullName = z.string().trim().min(2).max(120);
// 50 + space + 50 still fits the 120-character full_name column.
const personName = z.string().trim().min(1, 'Required').max(50);
const email = z.string().trim().toLowerCase().email().max(254);
const selectableRole = z.enum(SELECTABLE_ROLES);

// Everyone signs up as a passenger. A passenger becomes a driver in the app (POST /drivers).
// wantsToDrive only says which side of the app to open, not the role.
const register = z.strictObject({
  firstName: personName,
  lastName: personName,
  phone,
  email: email.optional(),
  password: newPassword,
  wantsToDrive: z.boolean().optional(),
});

const login = z.strictObject({
  phone,
  password: z.string().min(1).max(200),
});

const refresh = z.strictObject({
  refreshToken: z.string().min(1).max(200),
});

const otp = z.string().regex(/^\d{6}$/, 'The code must be 6 digits');

const verifyPhone = z.strictObject({ phone, otp });

const phoneOnly = z.strictObject({ phone });

const resetPassword = z.strictObject({ phone, otp, newPassword });

const changePassword = z
  .strictObject({
    currentPassword: z.string().min(1).max(200),
    newPassword,
  })
  .refine((body) => body.currentPassword !== body.newPassword, {
    message: 'The new password must be different from the current one',
    path: ['newPassword'],
  });

module.exports = {
  phone,
  newPassword,
  fullName,
  personName,
  email,
  selectableRole,
  register,
  login,
  refresh,
  verifyPhone,
  phoneOnly,
  resetPassword,
  changePassword,
};
