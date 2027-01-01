-- =============================================================================
-- PADEE · migrace 5 · tep a kalorie z hodinek (T6)
-- =============================================================================
-- Hodinky během zápasu měří tep a kalorie (HealthKit). Sloupce avg_heart_rate
-- a active_calories v tabulce matches už existují od první migrace, jen je
-- funkce save_watch_match zatím nevyplňovala.
--
-- Jediná změna proti předchozí verzi funkce jsou tyto dva sloupce v kroku 1.
-- Když klíče v JSONu chybí (starší aplikace, hráč nepovolil Zdraví), uloží se
-- null. "create or replace" zachová i práva ke spuštění (jen authenticated).
-- =============================================================================

create or replace function public.save_watch_match(p_match jsonb)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user     uuid := (select auth.uid());
  v_match_id uuid := (p_match ->> 'id')::uuid;
  v_ended_at timestamptz := (p_match ->> 'ended_at')::timestamptz;
  v_inserted uuid;
begin
  if v_user is null then
    raise exception 'Uložit zápas může jen přihlášený uživatel.'
      using errcode = '42501'; -- insufficient_privilege
  end if;

  if v_match_id is null then
    raise exception 'Chybí id zápasu.' using errcode = '22023'; -- invalid_parameter_value
  end if;

  -- Z hodinek přichází jen hotový zápas (dohraný nebo nedohraný).
  if p_match ->> 'status' not in ('finished', 'abandoned') then
    raise exception 'Neplatný stav zápasu: %', p_match ->> 'status' using errcode = '22023';
  end if;

  -- Pojistka proti nesmyslně velkým datům (reálný zápas má jednotky stovek bodů).
  if jsonb_array_length(coalesce(p_match -> 'points', '[]')) > 2000 then
    raise exception 'Zápas má příliš mnoho bodů.' using errcode = '22023';
  end if;

  -- 1) Zápas. Když už existuje (druhé doručení), insert se přeskočí.
  insert into public.matches (
    id, recorded_by, status, planned_sets, deuce_rule, tiebreak, final_set,
    first_server_team, started_at, ended_at, winner_team,
    avg_heart_rate, active_calories
  )
  values (
    v_match_id,
    v_user,
    (p_match ->> 'status')::public.match_status,
    (p_match ->> 'planned_sets')::smallint,
    (p_match ->> 'deuce_rule')::public.deuce_rule,
    (p_match ->> 'tiebreak')::boolean,
    (p_match ->> 'final_set')::public.final_set_format,
    (p_match ->> 'first_server_team')::smallint,
    (p_match ->> 'started_at')::timestamptz,
    v_ended_at,
    (p_match ->> 'winner_team')::smallint,
    (p_match ->> 'avg_heart_rate')::smallint,
    (p_match ->> 'active_calories')::integer
  )
  on conflict (id) do nothing
  returning id into v_inserted;

  if v_inserted is null then
    -- Zápas s tímto id už je v databázi. Pokud je náš, jde o opakované
    -- doručení a není co dělat. Cizí zápas přepsat nesmíme.
    if private.is_match_owner(v_match_id) then
      return v_match_id;
    end if;
    raise exception 'Zápas s tímto id patří jinému hráči.' using errcode = '42501';
  end if;

  -- 2) Zapisovatel hraje za tým 1 („MY“ na hodinkách). Spoluhráče
  --    a soupeře přidá později v aplikaci (cesta C, krok 3).
  insert into public.match_players (match_id, team, profile_id)
  values (v_match_id, 1, v_user);

  -- 3) Sety. jsonb_to_recordset převede pole JSON objektů na řádky.
  insert into public.sets (match_id, set_number, team1_games, team2_games, team1_tiebreak, team2_tiebreak)
  select v_match_id, s.set_number, s.team1_games, s.team2_games, s.team1_tiebreak, s.team2_tiebreak
  from jsonb_to_recordset(coalesce(p_match -> 'sets', '[]')) as s(
    set_number smallint, team1_games smallint, team2_games smallint,
    team1_tiebreak smallint, team2_tiebreak smallint
  );

  -- 4) Body. Když hodinky čas bodu neznají, použijeme konec zápasu.
  insert into public.points (
    match_id, seq, set_number, game_number, winner_team, server_team,
    is_golden_point, is_tiebreak, scored_at
  )
  select v_match_id, p.seq, p.set_number, p.game_number, p.winner_team, p.server_team,
         p.is_golden_point, p.is_tiebreak, coalesce(p.scored_at, v_ended_at, now())
  from jsonb_to_recordset(coalesce(p_match -> 'points', '[]')) as p(
    seq integer, set_number smallint, game_number smallint, winner_team smallint,
    server_team smallint, is_golden_point boolean, is_tiebreak boolean, scored_at timestamptz
  );

  return v_match_id;
end;
$$;
