const adminOrigin = 'http://localhost:5175';

export interface LocalAdminConfig {
  url: string;
  key: string;
}

export function adminConfig(origin: string, url: string | undefined, key: string | undefined): LocalAdminConfig | null {
  if (origin !== adminOrigin || !url || !key || !/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) return null;
  if (!/^http:\/\/(?:127\.0\.0\.1|localhost):[1-9][0-9]{0,4}\/?$/.test(url)) return null;
  try {
    return { url: new URL(url).origin, key };
  } catch {
    return null;
  }
}

export interface PasswordLink {
  type: 'invite' | 'recovery';
  tokenHash: string | null;
}

export function readPasswordLink(visited: URL, replace: (pathname: string) => void): PasswordLink | null {
  const type = { '/accept-invite': 'invite', '/recover-account': 'recovery' } as const;
  if (visited.pathname !== '/accept-invite' && visited.pathname !== '/recover-account') return null;
  const tokens = visited.searchParams.getAll('token_hash');
  if (visited.search || visited.hash) replace(visited.pathname);
  return { type: type[visited.pathname], tokenHash: tokens.length === 1 ? tokens[0] || null : null };
}
