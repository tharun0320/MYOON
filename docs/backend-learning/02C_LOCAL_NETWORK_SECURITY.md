# Step 02C: Local network security for the development stack

Date: 28 November 2026
Scope: one Windows Firewall rule on this computer. No code, no hosted change, no new feature.

## Status

| Item | Status |
|---|---|
| Exposure found | Postgres (54322), the API gateway (54321) and Mailpit (54324) were published on **all network interfaces**, on a Wi-Fi set to **Public**, where Docker Desktop has an inbound allow rule |
| Correction | **Applied**: inbound block rule `MYOON-LocalSupabase-BlockInbound` (TCP 54320–54329, all profiles) |
| Localhost still works | **Verified**: health checks; 01B 42/42 and 02B 73/73 integration checks; 3 + 3 local browser tests |
| Other devices blocked | **Owner spot check, 28 Nov 2026:** the owner opened the local service from a phone on the same Wi-Fi, and **it did not load**. That is one observation from one device, not comprehensive network-isolation testing. |
| Hosted Supabase | **Unchanged**: phone sign-in still off; no seller tables (checked after the change) |

## 1. What a network port is

A computer has one address on the network (this one is `192.168.1.4` on the Wi-Fi). A **port** is a numbered door on that address. Each running service listens behind its own door: the local Supabase API behind 54321, the database behind 54322, Mailpit behind 54324. To talk to a service, a program needs the address *and* the door number.

## 2. What localhost means

`localhost` (`127.0.0.1`, or `::1` in IPv6) is a special address meaning "this same computer". Traffic to it never leaves the machine, so nothing else on the Wi-Fi can use it.

A service can listen in one of two ways:
- on **localhost only**: reachable from this computer only;
- on **all interfaces** (`0.0.0.0` / `::`): reachable from this computer *and* from anything that can reach its Wi-Fi address.

## 3. Why Docker exposed the services

The Supabase CLI asks Docker to *publish* three container ports to the computer. It does not say "localhost only", and the CLI has **no setting** to make it (checked in CLI 3.2.0). So Docker Desktop listens on all interfaces:

| Port | Service | Inside Docker | Published before the fix | Risk if reachable from the Wi-Fi |
|---|---|---|---|---|
| 54321 | API gateway (Auth, REST, Edge Functions) | kong:8000 | `0.0.0.0` and `::` | Anyone could call the local APIs |
| 54322 | **Postgres** | db:5432 | `0.0.0.0` and `::` | Direct database login with the well-known local default credentials. **The most serious.** |
| 54324 | Mailpit web and API | mailpit:8025 | `0.0.0.0` and `::` | Read every local email, including business-email codes |
| — | Auth, PostgREST, Edge Runtime, Mailpit SMTP | internal only | not published | none |

Three facts together made this likely reachable from the network:
1. Docker listens on all interfaces (process `com.docker.backend`).
2. This computer's Wi-Fi is set to **Public**.
3. Windows Firewall has an enabled **inbound allow** rule, "Docker Desktop Backend" (Public profile, TCP/UDP, any port).

The gateway and database have been exposed since Step 01B. Mailpit has been exposed since Step 02B.

**Why not loopback-only binding?** It was preferred, but it isn't available in a narrow form:
- The Supabase CLI has no bind-address option.
- Docker's own option (`"ip": "127.0.0.1"` in `daemon.json`) changes **every** container on this computer and needs a Docker restart, so it is not narrowly scoped.

## 4. What Windows Firewall does, and what was changed

Windows Firewall checks every incoming connection against rules. A **block** rule always wins over an **allow** rule. It does **not** filter loopback traffic, so `localhost` is untouched.

**One rule was added** (created through an elevated prompt you approved):

| Setting | Value |
|---|---|
| Name / display name | `MYOON-LocalSupabase-BlockInbound` / "MYOON local Supabase dev ports - block inbound network access" |
| Group | `MYOON local development` |
| Direction, action | Inbound, **Block** |
| Protocol, ports | TCP **54320–54329**: the Supabase CLI port block in `local-dev/seller-auth/supabase/config.toml` (shadow DB 54320, API 54321, DB 54322, Studio 54323, Mailpit 54324, analytics 54327, pooler 54329) |
| Profiles | Domain, Private, Public (so it still holds if the Wi-Fi profile changes) |
| Remote addresses | Any (loopback is exempt anyway) |

**Command used:**

```powershell
New-NetFirewallRule -Name 'MYOON-LocalSupabase-BlockInbound' -DisplayName 'MYOON local Supabase dev ports - block inbound network access' -Group 'MYOON local development' -Direction Inbound -Action Block -Protocol TCP -LocalPort 54320-54329 -Profile Any -Enabled True
```

**What was not changed:**
- The firewall is still on, for all profiles.
- The Wi-Fi is still Public.
- Docker's allow rule is untouched.
- Docker settings are untouched.

**Interference check:**
- Before the change, only Docker (`com.docker.backend`, `wslrelay`) listened on 54320–54329. No other application uses these ports.
- No existing block rule covered them.
- Docker's allow rule still works for every other port.

## 5. How it was verified

| Check | Result |
|---|---|
| Rule present, enabled, Inbound Block, TCP 54320–54329, all profiles | Yes (read back with `Get-NetFirewallRule`) |
| `127.0.0.1` and `::1` on 54321, 54322 and 54324 | All connect |
| Auth health | v2.198.0 |
| Mailpit info | v1.31.3 |
| Postgres query | ok |
| Step 01B integration | **42 / 42** |
| Step 02B integration (includes the Edge Function → Mailpit path and stopping and restarting Mailpit) | **73 / 73** |
| Local browser tests through the seller portal: sign-in, and registration with the email code read from Mailpit | **3 / 3 + 3 / 3** |
| Hosted Supabase | Phone sign-in off, email and Google on; no `store_staff`, `seller_accounts` or `seller_private` objects |

**Owner observation (28 Nov 2026):** a phone on the same Wi-Fi could not load the local service. Recorded as a single spot check only; ports, protocols and devices were not tested systematically.

**Not verified by me:** reachability from another device.
- A connection from this computer to its own Wi-Fi address (`192.168.1.4`) still succeeds, before and after the rule. Windows treats traffic to its own address as local, so that test proves nothing either way.
- No second device was available to me.

### 6. One-minute check you can do (recommended)

1. Put a phone on the **same Wi-Fi**, with mobile data off.
2. In its browser, open `http://192.168.1.4:54324`.
   - **Expected now:** the page fails to load (times out).
   - Before the fix, it would have shown the Mailpit inbox.
3. Optionally try `http://192.168.1.4:54321/auth/v1/health`. It should also fail.

The computer's address can change; `ipconfig` shows the current one.

If either page loads, the rule is not working. Tell me, and it will be investigated before any further work.

## 7. How to reverse it

From an **administrator** PowerShell:

```powershell
Remove-NetFirewallRule -Name 'MYOON-LocalSupabase-BlockInbound'
```

To disable it temporarily without deleting it:

```powershell
Disable-NetFirewallRule -Name 'MYOON-LocalSupabase-BlockInbound'
```

The rule can also be found in *Windows Defender Firewall with Advanced Security → Inbound Rules → group "MYOON local development"*.

## 8. Authentication security register (still open, not resolved by this step)

| Launch blocker | Status |
|---|---|
| Real SMS delivery and real code expiry (DLT, provider) | Open (01A). Local tests use fixed codes. |
| Real email delivery through Resend | Open. Mailpit only; the Resend adapter fails closed. |
| Raw API account enumeration (`otp_disabled`; `messageId` difference) | Open (01B, 02B). The screen is safe; the raw API is not. |
| CAPTCHA and abuse protection | Open; mandatory before hosted registration (D7) |
| Phone-versus-email session assurance | Open. Supabase `amr` is `otp` for both; we fail closed (02B §9). |
| Account recovery and changes to login identity (phone change, added email or password) | Open. No recovery flow; an added email fails closed. |
| Cleanup of unconfirmed accounts | Open. Code requests can create unconfirmed users. |
| Hosted deployment and security verification | Open. Everything is local only. |
| **Local network exposure** | **Corrected locally** (this step); confirmation from another device is pending (section 6) |
