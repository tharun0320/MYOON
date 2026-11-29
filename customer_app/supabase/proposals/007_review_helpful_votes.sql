-- Myoon review "Helpful" votes. PROPOSAL ONLY (depends on 006). Not used by
-- the app until approved, applied and wired; the live screen shows no
-- Helpful action meanwhile.
--
-- One vote per signed-in customer per published review; undo deletes it.
-- Voters are never exposed: customers read only their own votes, and the
-- public sees counts through a narrow aggregate function.

create table public.review_helpful_votes (
  review_id uuid not null references public.reviews (id) on delete cascade,
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (review_id, user_id)
);

alter table public.review_helpful_votes enable row level security;
revoke all on public.review_helpful_votes from anon, authenticated;
grant select, delete on public.review_helpful_votes to authenticated;
grant insert (review_id) on public.review_helpful_votes to authenticated;

create policy review_helpful_votes_read_own on public.review_helpful_votes
  for select to authenticated using (user_id = auth.uid());
create policy review_helpful_votes_insert_own on public.review_helpful_votes
  for insert to authenticated with check (
    user_id = auth.uid()
    and exists (select 1 from public.reviews r where r.id = review_id));
    -- (reviews RLS: only published reviews are visible, so only those
    -- can be voted on)
create policy review_helpful_votes_delete_own on public.review_helpful_votes
  for delete to authenticated using (user_id = auth.uid());

-- Counts for published reviews only; returns no voter information.
create or replace function public.review_helpful_counts(p_review_ids uuid[])
returns table (review_id uuid, helpful_count bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id, count(v.user_id)
  from public.reviews r
  left join public.review_helpful_votes v on v.review_id = r.id
  where r.id = any (p_review_ids[1:50]) and r.status = 'published'
  group by r.id
$$;
revoke all on function public.review_helpful_counts(uuid[]) from public;
grant execute on function public.review_helpful_counts(uuid[])
  to anon, authenticated;

-- Rollback: drop function public.review_helpful_counts(uuid[]);
--           drop table public.review_helpful_votes;
