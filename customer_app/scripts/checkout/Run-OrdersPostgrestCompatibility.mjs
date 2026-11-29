// LOCAL TEST TOOLING ONLY — Step 7H PostgREST 14.18 vs 16.5 Compatibility & Conflict Contracts.
// Preserves all prior containers, SQL proposals/migrations, and Step 7G evidence untouched.
import {spawnSync, spawn, execFileSync} from 'node:child_process';
import {randomBytes, randomUUID, createHmac, createHash, timingSafeEqual} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(import.meta.dirname, '../..');
const step7gEvidence = path.join(root, 'artifacts/orders_jwt_acceptance');
const evidence = path.join(root, 'artifacts/orders_postgrest_compatibility');
fs.mkdirSync(evidence, {recursive: true});

const secrets = new Set();
function secret(s) {
  if (s) secrets.add(String(s));
  return s;
}
function safe(s) {
  s = String(s ?? '');
  for (const x of secrets) s = s.split(x).join('[REDACTED]');
  return s
    .replace(/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g, '[JWT REDACTED]')
    .replace(/postgres(?:ql)?:\/\/[^\s"']+/g, '[LOCAL DSN REDACTED]');
}

function docker(args, opts = {}) {
  const r = spawnSync('docker', ['--context', 'desktop-linux', ...args], {
    encoding: 'utf8',
    maxBuffer: 20 * 1024 * 1024,
    windowsHide: true,
    ...opts,
  });
  if (r.status !== 0) {
    throw Error(`Local Docker operation failed (${args[0]}): ${safe(r.stderr).slice(0, 400)}`);
  }
  return r.stdout.trim();
}

const delay = ms => new Promise(r => setTimeout(r, ms));

function sha256File(filePath) {
  return createHash('sha256').update(fs.readFileSync(filePath)).digest('hex').toUpperCase();
}

function collectBaseline() {
  if (Object.keys(process.env).some(k => /^(DOCKER|COMPOSE)_/.test(k))) {
    throw Error('Unexpected Docker environment overrides');
  }
  if (
    docker(['context', 'inspect', 'desktop-linux', '--format', '{{.Endpoints.docker.Host}}']) !==
    'npipe:////./pipe/dockerDesktopLinuxEngine'
  ) {
    throw Error('Docker context is not local desktop-linux');
  }

  const sqlFiles = [
    ...fs
      .readdirSync(path.join(root, 'supabase/proposals'))
      .filter(f => f.endsWith('.sql'))
      .sort()
      .map(f => path.join(root, 'supabase/proposals', f)),
    ...fs
      .readdirSync(path.join(root, 'supabase/migrations'))
      .filter(f => f.endsWith('.sql'))
      .sort()
      .map(f => path.join(root, 'supabase/migrations', f)),
  ];
  const sqlHashes = sqlFiles.map(f => ({Path: f, Hash: sha256File(f)}));

  const psLines = docker(['ps', '-a', '--format', '{{.ID}}|{{.Names}}|{{.State}}'])
    .split(/\r?\n/)
    .filter(Boolean);
  const containers = psLines.map(line => {
    const [shortId, name, state] = line.split('|');
    const inspect = JSON.parse(docker(['inspect', name]))[0];
    return {
      name,
      shortId,
      fullId: inspect.Id,
      running: Boolean(inspect.State.Running),
      state,
    };
  });

  const step7gFiles = [];
  function walk(dir) {
    if (!fs.existsSync(dir)) return;
    for (const entry of fs.readdirSync(dir, {withFileTypes: true})) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else step7gFiles.push({Path: path.relative(root, full), Hash: sha256File(full)});
    }
  }
  walk(step7gEvidence);

  fs.writeFileSync(path.join(evidence, 'baseline_sql_hashes.json'), JSON.stringify(sqlHashes, null, 2));
  fs.writeFileSync(path.join(evidence, 'baseline_containers.json'), JSON.stringify(containers, null, 2));
  fs.writeFileSync(path.join(evidence, 'baseline_step7g_evidence.json'), JSON.stringify(step7gFiles, null, 2));
  return {sqlHashes, containers, step7gFiles};
}

function sql(ctx, query, label = 'control query', db = 'postgres') {
  const r = spawnSync(
    'docker',
    [
      '--context',
      'desktop-linux',
      'exec',
      '-i',
      ctx.db,
      'psql',
      '-h',
      '/var/run/postgresql',
      '-U',
      'supabase_admin',
      '-d',
      db,
      '-At',
      '-v',
      'ON_ERROR_STOP=1',
    ],
    {input: query, encoding: 'utf8', maxBuffer: 10 * 1024 * 1024, windowsHide: true},
  );
  if (r.status !== 0) {
    fs.appendFileSync(
      path.join(evidence, 'sql_failures_redacted.log'),
      `${label}: ${safe(r.stderr).slice(0, 2000)}\n`,
    );
    throw Error(`Local SQL failed (${label}): ${safe(r.stderr).slice(0, 300)}`);
  }
  return r.stdout.trim();
}

function sqlAsync(ctx, query) {
  const p = spawn(
    'docker',
    [
      '--context',
      'desktop-linux',
      'exec',
      '-i',
      ctx.db,
      'psql',
      '-h',
      '/var/run/postgresql',
      '-U',
      'supabase_admin',
      '-d',
      'postgres',
      '-At',
      '-v',
      'ON_ERROR_STOP=1',
    ],
    {windowsHide: true},
  );
  let out = '';
  let err = '';
  p.stdout.on('data', c => {
    out += c;
  });
  p.stderr.on('data', c => {
    err += c;
  });
  const done = new Promise((resolve, reject) => {
    p.on('error', reject);
    p.on('close', code => resolve({code, stdout: out.trim(), stderr: safe(err).trim()}));
  });
  p.stdin.end(query);
  return {process: p, done};
}

function apply(ctx, file) {
  docker(['cp', path.join(root, file), `${ctx.db}:/tmp/apply.sql`]);
  const r = spawnSync(
    'docker',
    [
      '--context',
      'desktop-linux',
      'exec',
      ctx.db,
      'psql',
      '-h',
      '/var/run/postgresql',
      '-U',
      'postgres',
      '-d',
      'postgres',
      '-v',
      'ON_ERROR_STOP=1',
      '-1',
      '-f',
      '/tmp/apply.sql',
    ],
    {encoding: 'utf8', maxBuffer: 10 * 1024 * 1024, windowsHide: true},
  );
  if (r.status !== 0) {
    fs.appendFileSync(
      path.join(evidence, 'sql_failures_redacted.log'),
      `${file}: ${safe(r.stderr).slice(0, 2000)}\n`,
    );
    throw Error(`Local SQL file failed: ${file}`);
  }
  fs.writeFileSync(path.join(evidence, `apply_${path.basename(file)}.log`), safe(r.stdout + '\n' + r.stderr));
}

function httpRequest(ctx, serviceHost, targetPort, endpoint, {method = 'GET', body, token, headers = {}, maxTimeSec = 20} = {}) {
  if (!serviceHost || !endpoint.startsWith('/') || /[\r\n]/.test(endpoint)) {
    throw Error('Unexpected local HTTP target');
  }
  const config = [
    `url = ${JSON.stringify(`http://${serviceHost}:${targetPort}${endpoint}`)}`,
    'silent',
    'show-error',
    `max-time = ${maxTimeSec}`,
    `request = ${JSON.stringify(method)}`,
    'write-out = "\\n__HTTP_STATUS__%{http_code}"',
    ...(token ? [`header = ${JSON.stringify(`Authorization: Bearer ${token}`)}`] : []),
    ...Object.entries(headers).map(([k, v]) => `header = ${JSON.stringify(`${k}: ${v}`)}`),
    ...(body === undefined
      ? []
      : [`header = "Content-Type: application/json"`, `data = ${JSON.stringify(JSON.stringify(body))}`]),
  ].join('\n');

  return new Promise((resolve, reject) => {
    const started = Date.now();
    const p = spawn('docker', ['--context', 'desktop-linux', 'exec', '-i', ctx.db, 'curl', '--config', '-'], {
      windowsHide: true,
    });
    let out = '';
    let err = '';
    p.stdout.on('data', c => {
      out += c;
      if (out.length > 2_000_000) p.kill();
    });
    p.stderr.on('data', c => {
      err += c;
    });
    p.on('error', () => reject(Error('Local HTTP curl process error')));
    p.on('close', code => {
      const elapsedMs = Date.now() - started;
      const n = out.lastIndexOf('\n__HTTP_STATUS__');
      if (code === 28) {
        resolve({
          status: 0,
          timedOut: true,
          exitCode: code,
          elapsedMs,
          body: null,
          stderr: safe(err).trim(),
        });
        return;
      }
      if (code !== 0 || n < 0) {
        reject(Error(`Internal local HTTP transport failed (code=${code}): ${safe(err).slice(0, 300)}`));
        return;
      }
      const rawBody = out.slice(0, n);
      let parsed;
      try {
        parsed = JSON.parse(rawBody);
      } catch {
        parsed = rawBody;
      }
      resolve({
        status: Number(out.slice(n + 16)),
        timedOut: false,
        exitCode: 0,
        elapsedMs,
        body: parsed,
      });
    });
    p.stdin.end(config);
  });
}

function runEnv(args, env) {
  return docker(args, {env: {...process.env, ...env}});
}

async function setupEnvironment() {
  const tag = new Date().toISOString().replace(/\D/g, '').slice(0, 17);
  const ctx = {
    tag,
    db: `myoon-compat-db-${tag}`,
    auth: `myoon-compat-auth-${tag}`,
    rest14: `myoon-compat-rest14-${tag}`,
    rest16: `myoon-compat-rest16-${tag}`,
    network: `myoon-compat-net-${tag}`,
    applied: [],
  };

  const existingNames = docker(['ps', '-a', '--format', '{{.Names}}']).split(/\r?\n/);
  if ([ctx.db, ctx.auth, ctx.rest14, ctx.rest16].some(n => existingNames.includes(n))) {
    throw Error('Container name collision');
  }

  docker(['network', 'create', '--internal', ctx.network]);
  const pw = secret(randomBytes(32).toString('hex'));

  ctx.dbId = runEnv(
    [
      'run',
      '-d',
      '--pull=never',
      '--name',
      ctx.db,
      '--network',
      ctx.network,
      '--tmpfs',
      '/var/lib/postgresql/data:rw,nosuid,nodev,size=2048m',
      '-e',
      'POSTGRES_PASSWORD',
      'public.ecr.aws/supabase/postgres:17.11.0.006',
      'postgres',
      '-D',
      '/etc/postgresql',
      '-c',
      'listen_addresses=*',
      '-c',
      'unix_socket_directories=/var/run/postgresql',
    ],
    {POSTGRES_PASSWORD: pw},
  );

  for (let n = 0; n < 80; n++) {
    if (docker(['logs', ctx.db]).includes('PostgreSQL init process complete')) break;
    await delay(250);
    if (n === 79) throw Error('Database startup timeout');
  }

  const files = [
    '20261029172036_create_profiles',
    '20261104060738_home_catalog',
    '20261105085901_store_hours_exception_fix',
    '20261105183422_search_catalog',
    '20261106053715_search_stores',
    '20261106175528_product_details',
    '20261107071409_cart',
    '20261107135333_customer_addresses',
    '20261109122703_checkout_quotes',
  ]
    .map(n => `supabase/migrations/${n}.sql`)
    .concat(
      [
        '011_orders_foundation',
        '011_atomic_order_creation',
        '012_order_history_and_details',
        '013_order_cancellation',
        '014_seller_fulfillment',
        '015_dispatch_foundation',
        '016_rider_acceptance',
        '017_dispatch_fallback_and_notifications',
        '018_verified_boutique_handover',
        '019_verified_delivery_cod',
        '020_orders_security_reliability',
      ].map(n => `supabase/proposals/${n}.sql`),
    );

  for (const file of files) {
    apply(ctx, file);
    ctx.applied.push(file);
  }
  apply(ctx, 'supabase/tests/orders_postgrest_compat_local_only.sql');

  sql(
    ctx,
    `set log_statement='none';set pgaudit.log='none';alter role supabase_auth_admin with login password '${pw}';alter role authenticator with login password '${pw}';grant anon,authenticated to authenticator;`,
    'local service roles',
  );

  const jwtKey = secret(randomBytes(48).toString('hex'));
  const authEnv = {
    GOTRUE_API_HOST: '0.0.0.0',
    GOTRUE_API_PORT: '9999',
    API_EXTERNAL_URL: `http://${ctx.auth}:9999`,
    GOTRUE_DB_DRIVER: 'postgres',
    GOTRUE_DB_DATABASE_URL: `postgres://supabase_auth_admin:${pw}@${ctx.db}:5432/postgres`,
    GOTRUE_SITE_URL: `http://${ctx.auth}:9999`,
    GOTRUE_DISABLE_SIGNUP: 'false',
    GOTRUE_JWT_SECRET: jwtKey,
    GOTRUE_JWT_AUD: 'authenticated',
    GOTRUE_JWT_DEFAULT_GROUP_NAME: 'authenticated',
    GOTRUE_JWT_EXP: '3600',
    GOTRUE_EXTERNAL_EMAIL_ENABLED: 'true',
    GOTRUE_MAILER_AUTOCONFIRM: 'true',
    GOTRUE_EXTERNAL_PHONE_ENABLED: 'false',
    GOTRUE_LOG_LEVEL: 'error',
    GOTRUE_RATE_LIMIT_EMAIL_SENT: '1000',
    GOTRUE_RATE_LIMIT_SIGN_IN_SIGN_UP: '1000',
  };
  ctx.authId = runEnv(
    [
      'run',
      '-d',
      '--pull=never',
      '--name',
      ctx.auth,
      '--network',
      ctx.network,
      ...Object.keys(authEnv).flatMap(k => ['-e', k]),
      'public.ecr.aws/supabase/gotrue:v2.197.0',
    ],
    authEnv,
  );

  const restEnvCommon = {
    PGRST_DB_URI: `postgres://authenticator:${pw}@${ctx.db}:5432/postgres`,
    PGRST_DB_SCHEMAS: 'public',
    PGRST_DB_ANON_ROLE: 'anon',
    PGRST_DB_EXTRA_SEARCH_PATH: 'public,extensions',
    PGRST_JWT_SECRET: jwtKey,
    PGRST_JWT_AUD: 'authenticated',
    PGRST_SERVER_PORT: '3000',
    PGRST_LOG_LEVEL: 'error',
    PGRST_DB_TX_END: 'commit',
    PGRST_DB_MAX_ROWS: '1000',
  };

  ctx.rest14Id = runEnv(
    [
      'run',
      '-d',
      '--pull=never',
      '--name',
      ctx.rest14,
      '--network',
      ctx.network,
      ...Object.keys(restEnvCommon).flatMap(k => ['-e', k]),
      'postgrest/postgrest:v14.18',
    ],
    restEnvCommon,
  );

  ctx.rest16Id = runEnv(
    [
      'run',
      '-d',
      '--pull=never',
      '--name',
      ctx.rest16,
      '--network',
      ctx.network,
      ...Object.keys(restEnvCommon).flatMap(k => ['-e', k]),
      'postgrest/postgrest:v16.5',
    ],
    restEnvCommon,
  );

  for (const [host, port, endpoint] of [
    [ctx.auth, 9999, '/health'],
    [ctx.rest14, 3000, '/'],
    [ctx.rest16, 3000, '/'],
  ]) {
    let ready = false;
    for (let n = 0; n < 60; n++) {
      const r = await httpRequest(ctx, host, port, endpoint).catch(() => null);
      if (r && r.status === 200) {
        ready = true;
        break;
      }
      await delay(250);
    }
    if (!ready) {
      fs.writeFileSync(path.join(evidence, `startup_${host}.log`), safe(docker(['logs', host])).slice(-6000));
      throw Error(`Local HTTP service not ready: ${host}`);
    }
  }

  const netInspect = JSON.parse(docker(['network', 'inspect', ctx.network]))[0];
  if (!netInspect.Internal) throw Error('Docker network is not internal');

  const projections = [ctx.db, ctx.auth, ctx.rest14, ctx.rest16].map((n, i) => {
    const d = JSON.parse(docker(['inspect', n]))[0];
    if (
      d.Id !== [ctx.dbId, ctx.authId, ctx.rest14Id, ctx.rest16Id][i] ||
      Object.keys(d.NetworkSettings.Networks).join() !== ctx.network ||
      !d.State.Running
    ) {
      throw Error('Service isolation verification failed');
    }
    return {
      name: n,
      id: d.Id,
      image: d.Config.Image,
      imageId: d.Image,
      network: Object.keys(d.NetworkSettings.Networks),
      publishedPorts: d.NetworkSettings.Ports,
      mounts: d.Mounts.map(m => ({type: m.Type, destination: m.Destination})),
    };
  });

  const v14Ver = docker(['exec', ctx.rest14, '/bin/postgrest', '--version']);
  const v16Ver = docker(['exec', ctx.rest16, '/bin/postgrest', '--version']);
  const v14Digest = JSON.parse(docker(['image', 'inspect', 'postgrest/postgrest:v14.18']))[0].RepoDigests;
  const v16Digest = JSON.parse(docker(['image', 'inspect', 'postgrest/postgrest:v16.5']))[0].RepoDigests;

  const runtimeMeta = {
    tag: ctx.tag,
    network: ctx.network,
    internal: true,
    versions: {
      postgres: '17.11.0.006',
      gotrue: 'v2.197.0',
      postgrest14: {versionOutput: v14Ver, repoDigests: v14Digest},
      postgrest16: {versionOutput: v16Ver, repoDigests: v16Digest},
    },
    containers: projections,
  };
  fs.writeFileSync(path.join(evidence, 'runtime_isolation.json'), JSON.stringify(runtimeMeta, null, 2));

  ctx.pw = pw;
  ctx.jwtKey = jwtKey;
  ctx.passwordFor = label =>
    secret(createHmac('sha256', pw).update(`synthetic-compat-local:${label}`).digest('hex'));
  return ctx;
}

function pgErrorCount(ctx, code) {
  const r = spawnSync('docker', ['--context', 'desktop-linux', 'logs', ctx.db], {
    encoding: 'utf8',
    windowsHide: true,
    maxBuffer: 25 * 1024 * 1024,
  });
  if (r.status !== 0) throw Error('Cannot inspect isolated database error counts');
  const pattern =
    code === '40001'
      ? /ERROR:[^\n]*could not serialize access due to concurrent update/g
      : code === '40P01'
        ? /ERROR:[^\n]*deadlock detected/g
        : new RegExp(`ERROR:[^\\n]*${code}`, 'g');
  return ((r.stdout + '\n' + r.stderr).match(pattern) || []).length;
}

async function runSuite(ctx, baseline) {
  const run = Date.now().toString();
  const checks = [];
  const users = {};

  function check(label, ok, extra = {}) {
    checks.push({label, pass: Boolean(ok), ...extra});
    fs.writeFileSync(
      path.join(evidence, 'compatibility_checks.json'),
      JSON.stringify(
        {
          run,
          total: checks.length,
          passed: checks.filter(x => x.pass).length,
          failed: checks.filter(x => !x.pass && !x.blockedByV14Runtime).length,
          blockedOnV14Only: checks.filter(x => !x.pass && x.blockedByV14Runtime).length,
          checks,
        },
        null,
        2,
      ),
    );
    if (!ok && !extra.blockedByV14Runtime) {
      throw Error(`Verification check failed: ${label}`);
    }
  }

  // 1. Issue genuine GoTrue JWTs over HTTP
  for (const label of [
    'customerA',
    'customerB',
    'seller',
    'sellerOther',
    'riderA',
    'riderB',
    'unverified',
    'admin',
  ]) {
    const email = `${label.toLowerCase()}.${run}@local.invalid`;
    const password = ctx.passwordFor(email);
    let r = await httpRequest(ctx, ctx.auth, 9999, '/signup', {
      method: 'POST',
      body: {email, password},
    });
    check(`GoTrue signup ${label}`, r.status === 200);
    secret(r.body?.access_token);
    secret(r.body?.refresh_token);

    r = await httpRequest(ctx, ctx.auth, 9999, '/token?grant_type=password', {
      method: 'POST',
      body: {email, password},
    });
    secret(r.body?.access_token);
    secret(r.body?.refresh_token);
    check(`GoTrue password grant ${label}`, r.status === 200 && Boolean(r.body?.access_token));

    const token = secret(r.body.access_token);
    const [header, payload, signature] = token.split('.');
    const claims = JSON.parse(Buffer.from(payload, 'base64url'));
    const calculated = createHmac('sha256', ctx.jwtKey).update(`${header}.${payload}`).digest();
    check(
      `HS256 signature & claims ${label}`,
      timingSafeEqual(calculated, Buffer.from(signature, 'base64url')) &&
        claims.sub === r.body.user.id &&
        claims.role === 'authenticated' &&
        claims.aud === 'authenticated' &&
        claims.exp > Date.now() / 1000,
    );
    users[label] = {id: claims.sub, token};

    r = await httpRequest(ctx, ctx.auth, 9999, '/user', {token});
    check(`GoTrue /user verified ${label}`, r.status === 200 && r.body.id === claims.sub);
  }

  // Seed synthetic catalog & role fixtures
  const stem = `compat-${run}`;
  const store = `${stem}-store`;
  const offer = `${stem}-offer`;
  const product = `${stem}-product`;
  const other = `${stem}-other`;
  let fixture = fs.readFileSync(
    path.join(root, 'supabase/tests/orders_atomic_fixtures_local_only.sql'),
    'utf8',
  );
  fixture = fixture.slice(
    fixture.indexOf('insert into public.stores'),
    fixture.indexOf('insert into public.customer_addresses'),
  );
  fixture = fixture
    .replaceAll('gate-c-010-store', store)
    .replaceAll('gate-c-010-product', product)
    .replaceAll('gate-c-010-offer', offer);
  const ids = new Map();
  fixture = fixture
    .replace(/c0100000-0000-4000-8000-00000000000[1-4]/g, x => {
      if (!ids.has(x)) ids.set(x, randomUUID());
      return ids.get(x);
    })
    .replaceAll('99999999', `98${run.slice(-6)}`);

  sql(
    ctx,
    `begin;${fixture}
    update public.stores set location_verified=true, location=extensions.st_setsrid(extensions.st_makepoint(80.2337,13.0405),4326)::extensions.geography where id='${store}';
    update public.product_offers set stock_quantity=50 where id='${offer}';
    insert into orders_private.cod_permissions values('${store}',true);
    insert into public.stores(id,name,category_label,address,status,is_demo,is_verified) values('${other}','SYNTHETIC UNRELATED SELLER','TEST ONLY','TEST ONLY','approved',true,false);
    insert into public.store_staff(user_id,store_id,role) values('${users.seller.id}','${store}','owner'),('${users.sellerOther.id}','${other}','owner');
    insert into public.admin_users(user_id,role) values('${users.admin.id}','support_admin');
    insert into public.delivery_partners(user_id,full_name,phone_number,is_verified) values
      ('${users.riderA.id}','SYNTHETIC Rider A','9999999999',true),
      ('${users.riderB.id}','SYNTHETIC Rider B','9999999999',true),
      ('${users.unverified.id}','SYNTHETIC Unverified','9999999999',false);
    insert into public.delivery_zones(zone_code,name,boundary) values('COMPAT_${run}','SYNTHETIC COMPAT ZONE',extensions.st_geogfromtext('POLYGON((80.20 13.00,80.28 13.00,80.28 13.08,80.20 13.08,80.20 13.00))'));
    insert into jwt_acceptance_test.allowed_users values('${users.customerA.id}'),('${users.customerB.id}') on conflict do nothing;
    commit;`,
    'seed synthetic fixtures',
  );

  // ============================================================================
  // TASK 2 & 3: Genuine Concurrency Conflicts (v14.18 vs v16.5)
  // ============================================================================
  const conflictComparison = {v14_18: {}, v16_5: {}, multiWaveV14: {}, clientExhaustionV16: {}};

  for (const [runtimeLabel, restHost, isV16] of [
    ['v14.18', ctx.rest14, false],
    ['v16.5', ctx.rest16, true],
  ]) {
    sql(ctx, `update jwt_acceptance_test.counters set value=0;`, `reset counters for ${runtimeLabel}`);
    await delay(500);

    for (const [rpcName, argsPair, expectedCode, counterQuery, expectedAfterRollback, expectedAfterRetry] of [
      ['jwt_test_serialization', [{}, {}], '40001', 'id=3', '1', '2'],
      ['jwt_test_deadlock', [{p_first: 1}, {p_first: 2}], '40P01', 'id in (1,2)', '1,1', '2,2'],
    ]) {
      const call = idx =>
        httpRequest(ctx, restHost, 3000, `/rpc/${rpcName}`, {
          method: 'POST',
          body: argsPair[idx],
          token: users[idx === 0 ? 'customerA' : 'customerB'].token,
        });

      const beforeErrors = pgErrorCount(ctx, expectedCode);
      const started = Date.now();
      const pending = [call(0), call(1)];
      let overlap = [];
      for (let k = 0; k < 10; k++) {
        await delay(200);
        const raw = sql(
          ctx,
          `select coalesce(jsonb_agg(jsonb_build_object('pid',pid,'state',state,'wait_event_type',wait_event_type,'wait_event',wait_event,'blockers',pg_blocking_pids(pid))),'[]') from pg_stat_activity where application_name='${rpcName}' and state='active'`,
          `observe ${runtimeLabel} ${rpcName} overlap`,
        );
        overlap = JSON.parse(raw);
        if (overlap.length === 2) break;
      }

      check(
        `[${runtimeLabel}] ${rpcName} independent HTTP sessions genuinely overlap`,
        overlap.length === 2 && overlap[0].pid !== overlap[1].pid,
      );

      const responses = await Promise.all(pending);
      const elapsedMs = Date.now() - started;
      const engineErrors = pgErrorCount(ctx, expectedCode) - beforeErrors;

      check(`[${runtimeLabel}] PostgreSQL engine genuinely generated ${expectedCode}`, engineErrors > 0, {
        engineErrors,
      });

      const failedIdx = responses.findIndex(x => x.body?.code === expectedCode);
      const goodResp = responses.find(x => x.status === 200);
      const valuesBeforeClientRetry = sql(
        ctx,
        `select string_agg(value::text,',' order by id) from jwt_acceptance_test.counters where ${counterQuery}`,
        `counter state before client retry (${runtimeLabel} ${rpcName})`,
      );

      check(
        `[${runtimeLabel}] HTTP genuine ${expectedCode} error envelope returned to client`,
        failedIdx >= 0 && responses[failedIdx].status === 500 && Boolean(goodResp),
        {
          blockedByV14Runtime: !isV16 && failedIdx < 0,
          runtime: runtimeLabel,
          httpStatuses: responses.map(r => r.status),
          errorEnvelope: failedIdx >= 0 ? responses[failedIdx].body : null,
          reason:
            !isV16 && failedIdx < 0
              ? 'PostgREST 14.18 (hasql-transaction SQL.transaction) internally retries 40001/40P01 and returns HTTP 200'
              : undefined,
        },
      );

      let clientRetryAttempts = 0;
      let retryStatus = null;
      if (failedIdx >= 0) {
        // Verify failed transaction rolled back and was NOT internally retried by server
        check(
          `[${runtimeLabel}] ${rpcName} failed transaction rolled back cleanly without server retry`,
          valuesBeforeClientRetry === expectedAfterRollback && engineErrors === 1,
          {valuesBeforeClientRetry, engineErrors},
        );
        if (rpcName === 'jwt_test_serialization') {
          check(
            `[${runtimeLabel}] PostgREST transaction isolation is serializable`,
            goodResp?.body?.isolation === 'serializable',
          );
        }
        // Bounded client retry (max 2 retries, only for 40001 or 40P01)
        let retried;
        do {
          await delay(100);
          retried = await call(failedIdx);
          clientRetryAttempts++;
        } while (['40001', '40P01'].includes(retried.body?.code) && clientRetryAttempts < 2);
        retryStatus = retried.status;
        check(
          `[${runtimeLabel}] ${rpcName} bounded client retry succeeds (attempts=${clientRetryAttempts}<=2)`,
          retried.status === 200 && clientRetryAttempts >= 1 && clientRetryAttempts <= 2,
          {clientRetryAttempts, retryStatus},
        );
      } else {
        check(
          `[${runtimeLabel}] ${rpcName} internal server retry committed both transactions`,
          responses.every(x => x.status === 200) && valuesBeforeClientRetry === expectedAfterRetry,
        );
      }

      const finalValues = sql(
        ctx,
        `select string_agg(value::text,',' order by id) from jwt_acceptance_test.counters where ${counterQuery}`,
        `final counter values (${runtimeLabel} ${rpcName})`,
      );
      check(`[${runtimeLabel}] ${rpcName} final committed counter integrity`, finalValues === expectedAfterRetry, {
        finalValues,
      });

      const targetMap = isV16 ? conflictComparison.v16_5 : conflictComparison.v14_18;
      targetMap[expectedCode] = {
        rpc: rpcName,
        sqlState: expectedCode,
        engineErrorsGenerated: engineErrors,
        internalServerRetryOccurred: failedIdx < 0,
        overlapPids: overlap.map(o => o.pid),
        elapsedMs,
        initialHttpResponses: responses.map(r => ({status: r.status, body: r.body})),
        valuesBeforeClientRetry,
        clientRetryAttempts,
        clientRetryFinalStatus: retryStatus,
        finalValues,
        outcome: failedIdx >= 0 ? 'PASS' : 'BLOCKED_BY_RUNTIME',
      };
    }
  }

  // Prove v14.18 internal retry loop repeats across multiple collisions in a single HTTP request
  {
    sql(ctx, `update jwt_acceptance_test.counters set value=0 where id=4;`, 'reset counter 4');
    const before40001 = pgErrorCount(ctx, '40001');
    const longCall = httpRequest(ctx, ctx.rest14, 3000, '/rpc/jwt_test_serialization_window', {
      method: 'POST',
      body: {p_sleep_sec: 1.4},
      token: users.customerA.token,
    });
    await delay(250);
    const wave1 = await httpRequest(ctx, ctx.rest14, 3000, '/rpc/jwt_test_serialization_window', {
      method: 'POST',
      body: {p_sleep_sec: 0.1},
      token: users.customerB.token,
    });
    await delay(1400);
    const wave2 = await httpRequest(ctx, ctx.rest14, 3000, '/rpc/jwt_test_serialization_window', {
      method: 'POST',
      body: {p_sleep_sec: 0.1},
      token: users.customerB.token,
    });
    const longRes = await longCall;
    const multiErrors = pgErrorCount(ctx, '40001') - before40001;
    const finalCounter4 = sql(ctx, `select value from jwt_acceptance_test.counters where id=4`);
    conflictComparison.multiWaveV14 = {
      description:
        'Single HTTP request on PostgREST 14.18 collides with 2 sequential concurrent updates and retries internally multiple times without returning 40001 to client',
      engineErrorsDuringSingleRequest: multiErrors,
      longRequestHttpStatus: longRes.status,
      wave1Status: wave1.status,
      wave2Status: wave2.status,
      finalCounterValue: Number(finalCounter4),
    };
    check(
      '[v14.18] Multi-collision proof: single HTTP request internally retried >=2 times in hasql-transaction',
      multiErrors >= 2 && longRes.status === 200 && finalCounter4 === '3',
      conflictComparison.multiWaveV14,
    );
  }

  // Prove v16.5 bounded client retry stops after maxRetries=2 when contention persists
  {
    sql(ctx, `update jwt_acceptance_test.counters set value=0 where id=4;`, 'reset counter 4 for v16 cap');
    let attempts = 0;
    const maxRetries = 2; // 1 initial + 2 retries = 3 total attempts
    const statuses = [];
    const codes = [];
    while (attempts <= maxRetries) {
      attempts++;
      const [rVictim, rWinner] = await Promise.all([
        httpRequest(ctx, ctx.rest16, 3000, '/rpc/jwt_test_serialization_window', {
          method: 'POST',
          body: {p_sleep_sec: 0.6},
          token: users.customerA.token,
        }),
        (async () => {
          await delay(150);
          return httpRequest(ctx, ctx.rest16, 3000, '/rpc/jwt_test_serialization_window', {
            method: 'POST',
            body: {p_sleep_sec: 0.05},
            token: users.customerB.token,
          });
        })(),
      ]);
      statuses.push(rVictim.status);
      codes.push(rVictim.body?.code);
      if (!['40001', '40P01'].includes(rVictim.body?.code) || rWinner.status !== 200) break;
    }
    const finalCounter4 = sql(ctx, `select value from jwt_acceptance_test.counters where id=4`);
    conflictComparison.clientExhaustionV16 = {
      maxClientRetries: maxRetries,
      totalHttpAttemptsExecuted: attempts,
      victimHttpStatuses: statuses,
      victimErrorCodes: codes,
      committedWinnerUpdates: Number(finalCounter4),
    };
    check(
      '[v16.5] Bounded client retry stops deterministically at maxRetries=2 (3 total attempts) when 40001 persists',
      attempts === 3 && statuses.every(s => s === 500) && codes.every(c => c === '40001') && finalCounter4 === '3',
      conflictComparison.clientExhaustionV16,
    );
  }

  // ============================================================================
  // TASK 3 & 4: Error Mapping, Timeout/Interruption, UUID Reuse & Full Lifecycle
  // ============================================================================
  async function rpc16(who, name, body = {}, expected = 200) {
    const r = await httpRequest(ctx, ctx.rest16, 3000, `/rpc/${name}`, {
      method: 'POST',
      body,
      token: users[who]?.token,
    });
    check(`[v16.5] ${who || 'anon'} ${name} HTTP ${expected}`, r.status === expected, {
      http: r.status,
      code: r.body?.code,
    });
    return r.body;
  }

  async function denyBoth(who, name, body = {}, expectedCode = '42501', expectedStatus = 403) {
    for (const [label, host] of [
      ['v14.18', ctx.rest14],
      ['v16.5', ctx.rest16],
    ]) {
      const r = await httpRequest(ctx, host, 3000, `/rpc/${name}`, {
        method: 'POST',
        body,
        token: users[who]?.token,
      });
      check(
        `[${label}] ${who || 'anon'} denied ${name} (${expectedStatus}/${expectedCode})`,
        r.status === expectedStatus && r.body?.code === expectedCode,
        {http: r.status, code: r.body?.code, message: r.body?.message},
      );
    }
  }

  // Task 4: Verify error mappings across both v14.18 and v16.5
  await denyBoth(null, 'orders_list', {}, '42501', 401);
  await denyBoth('customerA', 'admin_list_notification_failures', {}, '42501', 403);
  await denyBoth('customerA', 'dispatch_cron_tick', {}, '42501', 403);
  await denyBoth('admin', 'dispatch_cron_tick', {}, '42501', 403);
  await denyBoth('admin', 'notification_outbox_process', {}, '42501', 403);
  await denyBoth('customerA', 'order_create_cod', {p_quote_id: null, p_request_id: null}, '22023', 400);

  for (const [label, host] of [
    ['v14.18', ctx.rest14],
    ['v16.5', ctx.rest16],
  ]) {
    let r = await httpRequest(ctx, host, 3000, '/orders_private', {
      token: users.customerA.token,
      headers: {'Accept-Profile': 'orders_private'},
    });
    check(`[${label}] Private schemaorders_private rejected 406/PGRST106`, r.status === 406 && r.body?.code === 'PGRST106');

    r = await httpRequest(ctx, host, 3000, '/rpc/create_cod_order', {
      method: 'POST',
      body: {},
      token: users.customerA.token,
    });
    check(`[${label}] Unexposed helper rejected 404/PGRST202`, r.status === 404 && r.body?.code === 'PGRST202');

    r = await httpRequest(ctx, host, 3000, '/fcm_device_tokens', {
      method: 'POST',
      body: {user_id: users.customerA.id, device_token: 'raw-insert-test', platform: 'android'},
      token: users.customerA.token,
    });
    check(`[${label}] Direct fcm_device_tokens write denied 403/42501`, r.status === 403 && r.body?.code === '42501');
  }

  // Create addresses & test HTTP timeout/interruption + UUID reuse on order_create_cod (v16.5)
  const addressPayload = {
    recipient_name: 'MYOON COMPATIBILITY TEST',
    contact_mobile: '9999999999',
    line1: 'TEST ONLY - 12 Panagal Park',
    line2: 'LOCAL ONLY',
    city: 'Chennai',
    state: 'Tamil Nadu',
    postal_code: '600018',
    label: 'other',
    is_default: true,
  };

  const addrA = await rpc16('customerA', 'address_save', {p_address: addressPayload, p_create: true});
  const addrAId = addrA.addresses?.[0]?.id;
  check('[v16.5] customerA address saved', Boolean(addrAId));

  await rpc16('customerA', 'cart_mutate', {
    p_operation: 'add',
    p_request_id: randomUUID(),
    p_offer_id: offer,
    p_quantity: 1,
  });
  const quoteA = await rpc16('customerA', 'checkout_quote', {
    p_store_id: store,
    p_address_id: addrAId,
    p_request_id: randomUUID(),
  });
  check('[v16.5] customerA READY quote issued', quoteA.status === 'READY');
  const quoteAId = quoteA.quote_id || quoteA.id;
  const orderAReqUuid = randomUUID();

  // Task 3: Test HTTP client timeout / connection interruption during in-flight lock wait + UUID reuse
  const lockSession = sqlAsync(
    ctx,
    `begin; select id from public.checkout_quotes where id='${quoteAId}' for update; select pg_sleep(2.4); commit;`,
  );
  await delay(250);

  const timedOutResp = await httpRequest(ctx, ctx.rest16, 3000, '/rpc/order_create_cod', {
    method: 'POST',
    body: {p_quote_id: quoteAId, p_request_id: orderAReqUuid},
    token: users.customerA.token,
    maxTimeSec: 1,
  });
  check('[v16.5] HTTP client timeout observed during lock hold (curl exit 28)', timedOutResp.timedOut === true, {
    timedOutResp,
  });

  await lockSession.done;
  await delay(600);

  // Verify no runaway server transactions remain active after lock release
  const activeAfterTimeout = Number(
    sql(
      ctx,
      "select count(*) from pg_stat_activity where usename='authenticator' and state='active'",
      'active transactions after HTTP timeout',
    ),
  );
  check('[v16.5] No runaway server transactions after HTTP timeout/disconnect', activeAfterTimeout === 0, {
    activeAfterTimeout,
  });

  // Client retries with the ORIGINAL request UUID
  const retryAfterTimeout = await rpc16('customerA', 'order_create_cod', {
    p_quote_id: quoteAId,
    p_request_id: orderAReqUuid,
  });
  const orderAId = retryAfterTimeout.order_id;
  check(
    '[v16.5] Retry with original request UUID after HTTP timeout returns single deterministic order',
    Boolean(orderAId) && ['ORDER_CREATED', 'ALREADY_CREATED'].includes(retryAfterTimeout.status),
    retryAfterTimeout,
  );

  // Second explicit retry with the same UUID
  const secondRetryA = await rpc16('customerA', 'order_create_cod', {
    p_quote_id: quoteAId,
    p_request_id: orderAReqUuid,
  });
  check(
    '[v16.5] Repeated request UUID reuse returns identical order_id without duplicate mutations',
    secondRetryA.order_id === orderAId,
  );

  // Verify no duplicate order, payment, inventory or audit mutations for Order A
  const orderACounts = JSON.parse(
    sql(
      ctx,
      `select jsonb_build_object(
        'orders_for_request', (select count(*) from public.orders where request_id='${orderAReqUuid}'),
        'payments_for_order', (select count(*) from public.order_payments where order_id='${orderAId}'),
        'items_for_order', (select count(*) from public.order_items where order_id='${orderAId}'),
        'placed_events', (select count(*) from public.order_status_events where order_id='${orderAId}' and to_status='placed'),
        'stock_remaining', (select stock_quantity from public.product_offers where id='${offer}')
      )`,
      'Order A idempotency counts',
    ),
  );
  check(
    '[v16.5] Zero duplicate order, payment, item, inventory or audit mutations after timeout + UUID retry',
    orderACounts.orders_for_request === 1 &&
      orderACounts.payments_for_order === 1 &&
      orderACounts.items_for_order === 1 &&
      orderACounts.placed_events === 1 &&
      orderACounts.stock_remaining === 49,
    orderACounts,
  );

  // Customer B creates an order and cancels it (with idempotent retry)
  const addrB = await rpc16('customerB', 'address_save', {p_address: addressPayload, p_create: true});
  const addrBId = addrB.addresses?.[0]?.id;
  await rpc16('customerB', 'cart_mutate', {
    p_operation: 'add',
    p_request_id: randomUUID(),
    p_offer_id: offer,
    p_quantity: 1,
  });
  const quoteB = await rpc16('customerB', 'checkout_quote', {
    p_store_id: store,
    p_address_id: addrBId,
    p_request_id: randomUUID(),
  });
  const orderB = await rpc16('customerB', 'order_create_cod', {
    p_quote_id: quoteB.quote_id || quoteB.id,
    p_request_id: randomUUID(),
  });
  const orderBId = orderB.order_id;
  check('[v16.5] Stock after second order is 48', sql(ctx, `select stock_quantity from public.product_offers where id='${offer}'`) === '48');

  await rpc16('customerB', 'order_cancel', {p_order_id: orderBId, p_reason: 'COMPAT TEST'});
  await rpc16('customerB', 'order_cancel', {p_order_id: orderBId, p_reason: 'COMPAT TEST'});
  check(
    '[v16.5] Cancellation and retry restore stock exactly once (to 49)',
    sql(ctx, `select stock_quantity from public.product_offers where id='${offer}'`) === '49',
  );

  // Task 4: Verify 55000 permanent business errors on BOTH v14.18 and v16.5 (no internal retries)
  const before55000 = pgErrorCount(ctx, 'Cannot advance cancelled order');
  await denyBoth('seller', 'order_confirm', {p_order_id: orderBId}, '55000', 500);
  const after55000 = pgErrorCount(ctx, 'Cannot advance cancelled order') - before55000;
  check(
    'Permanent 55000 error is NOT internally retried by either v14.18 or v16.5 (1 error per request)',
    after55000 === 2,
    {engineErrorsForTwoRequests: after55000},
  );

  // Advance Order A through full lifecycle on PostgREST 16.5
  for (const [fn, st] of [
    ['order_confirm', 'confirmed'],
    ['order_pack', 'packing'],
    ['order_ready_for_delivery', 'ready_for_delivery'],
  ]) {
    await rpc16('seller', fn, {p_order_id: orderAId});
    const det = (await rpc16('customerA', 'order_details', {p_order_id: orderAId})).order;
    check(`[v16.5] Order A advanced to ${st}`, det.status === st && det.delivery_partner == null);
  }

  // Permanent 55000 when trying to re-confirm an order in ready_for_delivery
  await denyBoth('seller', 'order_confirm', {p_order_id: orderAId}, '55000', 500);

  // Dispatch, claim, handover, delivery code, cash tender, and COD completion on v16.5
  for (const r of ['riderA', 'riderB']) {
    await rpc16(r, 'rider_update_presence', {p_lat: 13.0405, p_lng: 80.2337});
  }
  await rpc16('seller', 'order_dispatch_create_wave', {p_order_id: orderAId});
  const offersA = await rpc16('riderA', 'rider_get_active_offers');
  const offerRowA = offersA.offers.find(x => x.order_id === orderAId);
  check('[v16.5] Rider A offer visible', Boolean(offerRowA));

  const claimA = await rpc16('riderA', 'order_claim_delivery', {p_offer_id: offerRowA.offer_id});
  check('[v16.5] Rider A claimed delivery', claimA.status === 'ASSIGNED');

  const handoverReq = randomUUID();
  const h1 = await rpc16('seller', 'order_acknowledge_handover', {
    p_order_id: orderAId,
    p_assignment_id: claimA.assignment_id,
    p_request_id: handoverReq,
  });
  const h1Retry = await rpc16('seller', 'order_acknowledge_handover', {
    p_order_id: orderAId,
    p_assignment_id: claimA.assignment_id,
    p_request_id: handoverReq,
  });
  check('[v16.5] Handover acknowledgment idempotent on UUID reuse', h1.handover_id === h1Retry.handover_id);

  const pickup = await rpc16('riderA', 'rider_confirm_handover', {p_handover_id: h1.handover_id});
  check('[v16.5] Rider confirmed pickup -> out_for_delivery', pickup.status === 'PICKED_UP');

  const codeRes = await rpc16('customerA', 'order_create_delivery_code', {
    p_order_id: orderAId,
    p_request_id: randomUUID(),
  });
  secret(codeRes.delivery_code);
  check('[v16.5] Customer delivery code issued', codeRes.status === 'ISSUED');

  const tenderReq = randomUUID();
  await rpc16('customerA', 'order_acknowledge_cod_tendered', {
    p_order_id: orderAId,
    p_cash_tendered: true,
    p_request_id: tenderReq,
  });

  const detBeforeComplete = (await rpc16('customerA', 'order_details', {p_order_id: orderAId})).order;
  const completeReq = randomUUID();
  const completeArgs = {
    p_order_id: orderAId,
    p_delivery_code: codeRes.delivery_code,
    p_collected_amount_paise: detBeforeComplete.total_payable_paise,
    p_cash_received: true,
    p_request_id: completeReq,
  };
  const complete1 = await rpc16('riderA', 'order_complete_cod_delivery', completeArgs);
  const complete2 = await rpc16('riderA', 'order_complete_cod_delivery', completeArgs);
  const recovered = await rpc16('riderA', 'order_get_cod_completion_result', {p_request_id: completeReq});
  check(
    '[v16.5] COD completion & UUID retry idempotent receipt',
    complete1.status === 'COMPLETED' &&
      complete2.receipt_id === complete1.receipt_id &&
      recovered.receipt_id === complete1.receipt_id,
  );

  const detFinal = (await rpc16('customerA', 'order_details', {p_order_id: orderAId})).order;
  check(
    '[v16.5] Final order delivered, payment collected, contact masked, stock 49',
    detFinal.status === 'delivered' &&
      detFinal.payment_status === 'collected' &&
      detFinal.delivery_partner == null &&
      sql(ctx, `select stock_quantity from public.product_offers where id='${offer}'`) === '49',
  );

  // Verify no active HTTP transactions remain
  const finalActiveTx = Number(
    sql(
      ctx,
      "select count(*) from pg_stat_activity where usename='authenticator' and state='active'",
      'settled final API sessions',
    ),
  );
  check('Zero active authenticator transactions at end of run', finalActiveTx === 0, {finalActiveTx});

  // Verify preservation of all 31 SQL hashes, all 35 prior containers, and Step 7G evidence
  const postSqlHashes = baseline.sqlHashes.map(x => ({
    ...x,
    unchanged: sha256File(x.Path) === x.Hash,
  }));
  const postContainers = baseline.containers.map(c => {
    const inspect = JSON.parse(docker(['inspect', c.name]))[0];
    return {
      name: c.name,
      idUnchanged: inspect.Id === c.fullId,
      runningUnchanged: Boolean(inspect.State.Running) === c.running,
    };
  });
  const postStep7g = baseline.step7gFiles.map(f => ({
    ...f,
    unchanged: sha256File(path.join(root, f.Path)) === f.Hash,
  }));

  const preservation = {
    allSqlHashesUnchanged: postSqlHashes.every(x => x.unchanged),
    sqlFileCount: postSqlHashes.length,
    allPriorContainersPreserved: postContainers.every(x => x.idUnchanged && x.runningUnchanged),
    priorContainerCount: postContainers.length,
    allStep7gEvidenceUnchanged: postStep7g.every(x => x.unchanged),
    step7gEvidenceFileCount: postStep7g.length,
    activeHttpTransactions: finalActiveTx,
    gitHead: execFileSync('git', ['rev-parse', 'HEAD'], {cwd: root, encoding: 'utf8', windowsHide: true}).trim(),
  };

  check(
    'Preservation: 31 SQL hashes, all prior containers, and Step 7G evidence unchanged',
    preservation.allSqlHashesUnchanged &&
      preservation.allPriorContainersPreserved &&
      preservation.allStep7gEvidenceUnchanged,
    preservation,
  );

  fs.writeFileSync(path.join(evidence, 'conflict_comparison.json'), JSON.stringify(conflictComparison, null, 2));
  fs.writeFileSync(path.join(evidence, 'preservation_check.json'), JSON.stringify(preservation, null, 2));

  return {checks, conflictComparison, preservation};
}

const baseline = collectBaseline();
const ctx = await setupEnvironment();
const summary = await runSuite(ctx, baseline);
console.log(
  `PASS Step 7H Compatibility Suite: ${summary.checks.filter(x => x.pass).length} passed, ${
    summary.checks.filter(x => !x.pass && x.blockedByV14Runtime).length
  } expected v14.18 runtime blocks reproduced, v16.5 passed all 40001/40P01 HTTP conflict & bounded retry checks.`,
);
