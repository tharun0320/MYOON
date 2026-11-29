/**
 * Server-side email delivery adapter (Step 02B).
 *
 * - `mailpit`: LOCAL ONLY. Posts to Mailpit's HTTP send API (POST /api/v1/send) on the local
 *   Docker network. Nothing leaves the machine.
 * - `resend`: the future hosted adapter. Deliberately NOT implemented in Step 02B: no Resend
 *   account, key or endpoint exists here, so external delivery is impossible in this mode.
 */
export interface OutgoingEmail {
  readonly to: string;
  readonly subject: string;
  readonly text: string;
}

export interface Mailer {
  send(message: OutgoingEmail): Promise<boolean>;
}

const LOCAL_MAILPIT = /^http:\/\/supabase_inbucket_myoon-seller-auth-local:8025$/;

export function createMailer(provider: string | undefined, mailpitUrl: string | undefined): Mailer | null {
  if (provider === 'mailpit' && mailpitUrl !== undefined && LOCAL_MAILPIT.test(mailpitUrl)) {
    return {
      async send({ to, subject, text }) {
        try {
          const response = await fetch(`${mailpitUrl}/api/v1/send`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ From: { Email: 'no-reply@myoon.local', Name: 'MYOON' }, To: [{ Email: to }], Subject: subject, Text: text }),
            signal: AbortSignal.timeout(5000),
          });
          return response.ok;
        } catch {
          return false;
        }
      },
    };
  }
  // 'resend' and anything else: not available in Step 02B (fails closed).
  return null;
}
