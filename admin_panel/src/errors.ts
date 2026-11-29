export type AdminFailureKind =
  | 'sign-in' | 'access' | 'code' | 'fresh-mfa' | 'revision' | 'validation' | 'link'
  | 'address' | 'delivery' | 'temporary';

const failureText: Record<AdminFailureKind, string> = {
  'sign-in': 'Could not sign in with those credentials.',
  access: 'This request is unavailable with your current access.',
  code: 'Could not verify the code. Enter the current code from your authenticator app.',
  'fresh-mfa': 'This action requires a fresh authenticator code. Enter a new code and try again.',
  revision: 'This employee changed since you opened the form. The list has been refreshed.',
  validation: 'Check the information you entered and try again.',
  link: 'This link is missing, invalid, or expired. Ask a Super Admin for a new link.',
  address: 'This work email is unavailable. Check the address or ask the employee for a dedicated account.',
  delivery: 'Email delivery could not be confirmed. Check Mailpit before retrying.',
  temporary: 'The local service could not complete this request. Try again.',
};

export class AdminFailure extends Error {
  constructor(readonly kind: AdminFailureKind) {
    super(failureText[kind]);
  }
}

export function errorText(error: unknown): string {
  return error instanceof AdminFailure ? error.message : failureText.temporary;
}
