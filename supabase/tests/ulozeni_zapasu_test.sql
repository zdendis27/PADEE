-- =============================================================================
-- Test: uložení zápasu z hodinek funkcí save_watch_match (T10)
-- =============================================================================
-- Spuštění stejně jako ostatní testy:  supabase test db
--
-- Postavy:
--   Alice  nahraje zápas z hodinek (dvakrát, jako by se doručil podruhé)
--   Bob    zkusí podstrčit zápas se stejným id
-- JSON odpovídá MatchUpload v balíčku PadelSync.
-- =============================================================================

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(13);

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'alice@example.com', '{"full_name": "Alice"}'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'bob@example.com',   '{"full_name": "Bob"}');

-- Zápas: tiebreak 6:6 rozehraný 0:2, uložený jako nedohraný; 3 body ukázkově
-- (u posledního bodu hodinky neznají čas).
create temporary table payload as select $json$
{
  "id": "33333333-0000-0000-0000-000000000003",
  "status": "abandoned",
  "planned_sets": 3,
  "deuce_rule": "star_point",
  "tiebreak": true,
  "final_set": "super_tiebreak",
  "first_server_team": 2,
  "started_at": "2026-12-08T17:00:00.000Z",
  "ended_at": "2026-12-08T18:10:30.500Z",
  "avg_heart_rate": 142,
  "active_calories": 610,
  "sets": [
    {"set_number": 1, "team1_games": 6, "team2_games": 4},
    {"set_number": 2, "team1_games": 6, "team2_games": 6, "team1_tiebreak": 0, "team2_tiebreak": 2}
  ],
  "points": [
    {"seq": 1, "set_number": 1, "game_number": 1, "winner_team": 1, "server_team": 2,
     "is_golden_point": false, "is_tiebreak": false, "scored_at": "2026-12-08T17:01:00.000Z"},
    {"seq": 2, "set_number": 1, "game_number": 1, "winner_team": 2, "server_team": 2,
     "is_golden_point": true, "is_tiebreak": false, "scored_at": "2026-12-08T17:02:00.000Z"},
    {"seq": 3, "set_number": 2, "game_number": 13, "winner_team": 2, "server_team": 1,
     "is_golden_point": false, "is_tiebreak": true}
  ]
}
$json$::jsonb as j;
grant select on payload to anon, authenticated;


-- -----------------------------------------------------------------------------
-- Nepřihlášený klient funkci volat nesmí
-- -----------------------------------------------------------------------------
set local role anon;
set local request.jwt.claims = '{"role": "anon"}';

select throws_ok(
  $$ select public.save_watch_match((select j from payload)) $$,
  '42501', null,
  'Nepřihlášený klient zápas uložit nemůže'
);


-- -----------------------------------------------------------------------------
-- Alice uloží zápas z hodinek
-- -----------------------------------------------------------------------------
set local role authenticated;
set local request.jwt.claims = '{"sub": "aaaaaaaa-0000-0000-0000-000000000001", "role": "authenticated"}';

select is(
  public.save_watch_match((select j from payload)),
  '33333333-0000-0000-0000-000000000003'::uuid,
  'Funkce vrátí id uloženého zápasu'
);

select is(
  (select format('%s|%s|%s|%s|%s|%s', recorded_by, status, deuce_rule, final_set, first_server_team, winner_team)
   from public.matches where id = '33333333-0000-0000-0000-000000000003'),
  'aaaaaaaa-0000-0000-0000-000000000001|abandoned|star_point|super_tiebreak|2|',
  'Zápas má Alici jako zapisovatelku, správná pravidla a žádného vítěze'
);

select is(
  (select ended_at - started_at from public.matches where id = '33333333-0000-0000-0000-000000000003'),
  interval '1 hour 10 minutes 30.5 seconds',
  'Začátek a konec zápasu se uložily i s milisekundami'
);

select is(
  (select format('%s|%s', avg_heart_rate, active_calories) from public.matches
   where id = '33333333-0000-0000-0000-000000000003'),
  '142|610',
  'Uložil se tep a kalorie z hodinek'
);

select is(
  (select string_agg(format('%s:%s(%s:%s)', team1_games, team2_games, team1_tiebreak, team2_tiebreak), ' ' order by set_number)
   from public.sets where match_id = '33333333-0000-0000-0000-000000000003'),
  '6:4(:) 6:6(0:2)',
  'Sety se uložily včetně rozehraného tiebreaku'
);

select is(
  (select count(*)::int from public.points where match_id = '33333333-0000-0000-0000-000000000003'),
  3,
  'Uložily se všechny body'
);

select is(
  (select scored_at from public.points where match_id = '33333333-0000-0000-0000-000000000003' and seq = 3),
  '2026-12-08T18:10:30.500Z'::timestamptz,
  'Bod bez času dostal čas konce zápasu'
);

select is(
  (select team::int from public.match_players
   where match_id = '33333333-0000-0000-0000-000000000003' and profile_id = 'aaaaaaaa-0000-0000-0000-000000000001'),
  1,
  'Alice je v zápase jako hráčka týmu 1'
);

select lives_ok(
  $$ select public.save_watch_match((select j from payload)) $$,
  'Druhé doručení stejného zápasu neskončí chybou'
);

select is(
  (select count(*)::int from public.points where match_id = '33333333-0000-0000-0000-000000000003')
    + (select count(*)::int from public.matches where id = '33333333-0000-0000-0000-000000000003'),
  4,
  'Druhé doručení nic nezdvojilo'
);


-- -----------------------------------------------------------------------------
-- Bob zkusí uložit zápas se stejným id
-- -----------------------------------------------------------------------------
set local request.jwt.claims = '{"sub": "bbbbbbbb-0000-0000-0000-000000000002", "role": "authenticated"}';

select throws_ok(
  $$ select public.save_watch_match((select j from payload)) $$,
  '42501', null,
  'Cizí zápas se stejným id přepsat nejde'
);

select throws_ok(
  $$ select public.save_watch_match(jsonb_set((select j from payload), '{status}', '"in_progress"')) $$,
  '22023', null,
  'Rozehraný zápas (in_progress) funkce nepřijme'
);

select * from finish();
rollback;
