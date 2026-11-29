import { createAdminEmployeeHandler } from './handler.ts';

const localMail = Deno.env.get('MAIL_PROVIDER') === 'mailpit'
  && Deno.env.get('MAILPIT_URL') === 'http://supabase_inbucket_myoon-seller-auth-local:8025';

Deno.serve(createAdminEmployeeHandler({
  url: localMail ? Deno.env.get('SUPABASE_URL') ?? '' : '',
  anonKey: Deno.env.get('SUPABASE_ANON_KEY') ?? '',
  serviceKey: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
}));
