-- =============================================================================
-- PADEE · migrace 3 · zabezpečení profilů a pravidla zápasu podle PadelEngine (T4)
-- =============================================================================
-- Co se mění:
--   1. profiles   uživatel smí měnit jen vybrané sloupce svého profilu.
--                 Dřív mohl přes API přepsat i své PADEE ID (kolikrát chtěl)
--                 a příznak padee_id_changed, tedy obejít pravidlo „změna jen jednou“.
--   2. profiles   avatar_url musí být https adresa (žádné javascript:, file: apod.).
--   3. profiles   ruční insert profilu se ruší, profil zakládá vždy jen trigger.
--   4. auth       trigger po registraci ořízne jméno na 60 znaků. Delší jméno
--                 by porušilo kontrolu sloupce a registrace by celá selhala.
--   5. matches    pravidla zápasu odpovídají MatchRules v PadelEngine:
--                 golden_point (ano/ne) → deuce_rule (výhody / Golden / Star Point),
--                 nový sloupec final_set (celý set / super tiebreak),
--                 planned_sets jen 1, 3 nebo 5.
--   6. sets       gemy už nejsou omezené na 7, aby šel uložit set bez tiebreaku (např. 8:6).
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 1–3. profiles
-- -----------------------------------------------------------------------------
-- RLS říká, KTERÉ řádky smí uživatel měnit (jen svůj profil). Práva na sloupce
-- (column privileges) říkají, KTERÉ sloupce v nich. Potřebujeme obojí.
revoke update on public.profiles from anon, authenticated;
grant update (display_name, avatar_url, level, home_club_id)
  on public.profiles to authenticated;
-- PADEE ID půjde změnit jednou přes samostatnou funkci (security definer),
-- až bude potřeba (Social, T13).

alter table public.profiles
  add constraint profiles_avatar_url_https
  check (avatar_url is null or avatar_url ~ '^https://');

-- Profil vzniká jen triggerem handle_new_user, aplikace ho nikdy nezakládá.
drop policy "Uživatel založí jen svůj profil" on public.profiles;
revoke insert on public.profiles from anon, authenticated;


-- -----------------------------------------------------------------------------
-- 4. Registrace: jméno nejvýš 60 znaků, prázdné jméno = null
-- -----------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, padee_id, display_name)
  values (
    new.id,
    public.generate_padee_id(),
    left(
      nullif(trim(coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name')), ''),
      60
    )
  );
  return new;
end;
$$;


-- -----------------------------------------------------------------------------
-- 5. matches: pravidla zápasu
-- -----------------------------------------------------------------------------
-- Hodnoty odpovídají MatchRules.DeuceRule a MatchRules.FinalSetFormat v PadelEngine.
create type public.deuce_rule as enum ('advantage', 'golden_point', 'star_point');
create type public.final_set_format as enum ('full_set', 'super_tiebreak');

alter table public.matches
  add column deuce_rule public.deuce_rule not null default 'golden_point',
  add column final_set  public.final_set_format not null default 'full_set';

-- Převod případných existujících zápasů ze starého sloupce.
update public.matches
  set deuce_rule = case when golden_point then 'golden_point' else 'advantage' end::public.deuce_rule;

alter table public.matches drop column golden_point;

alter table public.matches drop constraint matches_planned_sets_check;
alter table public.matches
  add constraint matches_planned_sets_check check (planned_sets in (1, 3, 5));


-- -----------------------------------------------------------------------------
-- 6. sets: set bez tiebreaku může skončit třeba 8:6
-- -----------------------------------------------------------------------------
-- Horní mez 50 jen jako pojistka proti nesmyslným datům.
alter table public.sets drop constraint sets_team1_games_check;
alter table public.sets drop constraint sets_team2_games_check;
alter table public.sets
  add constraint sets_team1_games_check check (team1_games between 0 and 50),
  add constraint sets_team2_games_check check (team2_games between 0 and 50);
