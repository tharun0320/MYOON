export const adminOrigin = 'http://localhost:5175';

export function isLocalEmployeeEmail(email: unknown): email is string {
  return typeof email === 'string' && email.length <= 254
    && /^[a-z0-9][a-z0-9._+-]*@myoon-admin\.test$/.test(email);
}

export function isUuid(value: unknown): value is string {
  return typeof value === 'string' && /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(value);
}

export function postJson(fetcher: typeof fetch, url: string, apiKey: string, authorization: string, body: object) {
  return fetcher(url, {
    method: 'POST',
    headers: { apikey: apiKey, Authorization: authorization, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
    redirect: 'error',
    signal: AbortSignal.timeout(10_000),
  });
}

export function inviteEmployeeAuthUser(fetcher: typeof fetch, url: string, serviceKey: string, email: string, deliveryNonce: string) {
  return postJson(fetcher, `${url}/auth/v1/invite?redirect_to=${encodeURIComponent(`${adminOrigin}/accept-invite`)}`,
    serviceKey, `Bearer ${serviceKey}`, { email, data: { myoon_employee_invite: deliveryNonce } });
}

export function recoverEmployeeAuthUser(fetcher: typeof fetch, url: string, anonKey: string, email: string) {
  return postJson(fetcher, `${url}/auth/v1/recover?redirect_to=${encodeURIComponent(`${adminOrigin}/recover-account`)}`,
    anonKey, `Bearer ${anonKey}`, { email });
}
