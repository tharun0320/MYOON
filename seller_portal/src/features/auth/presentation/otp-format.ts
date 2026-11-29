/** Shared by /register and /sign-in (moved unchanged from RegisterPage.tsx in Step 01B). */
export const digitsOnly = (value: string) => value.replace(/\D/g, '');
export const groupMobile = (value: string) => (value.length > 5 ? `${value.slice(0, 5)} ${value.slice(5)}` : value);
export const clock = (seconds: number) => `${String(Math.floor(seconds / 60))}:${String(seconds % 60).padStart(2, '0')}`;
