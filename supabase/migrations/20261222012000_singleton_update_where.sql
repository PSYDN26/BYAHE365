-- Fix (Sherwin, Dec 22 2026): saving "Riders and dispatch" on staging said
-- "UPDATE requires a WHERE clause" (code 21000). Supabase runs pg-safeupdate
-- for Data API calls, so an UPDATE of a one-row settings table needs a WHERE.
-- Both singleton settings saves now say `where id`.

create or replace function core.admin_save_dispatch_settings(p_pause_without_riders boolean, p_rider_job_radius_m integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
begin
  perform core.require_staff(2);
  if p_pause_without_riders is null or p_rider_job_radius_m is null
     or p_rider_job_radius_m not between 1000 and 30000 then
    raise exception 'bad_settings' using errcode = '22023';
  end if;
  update core.dispatch_settings set
    pause_without_riders = p_pause_without_riders,
    rider_job_radius_m = p_rider_job_radius_m,
    updated_at = now()
  where id;
  perform core.audit('dispatch.settings', 'dispatch_settings', 'singleton',
    jsonb_build_object('pause_without_riders', p_pause_without_riders, 'rider_job_radius_m', p_rider_job_radius_m));
end;
$$;

create or replace function core.admin_save_home_settings(p_mode text, p_count smallint, p_w_orders smallint, p_w_recommend smallint, p_w_distance smallint, p_w_reviews smallint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
begin
  perform core.require_staff(2);
  if p_mode not in ('manual', 'auto') or p_count not between 3 and 5
     or least(p_w_orders, p_w_recommend, p_w_distance, p_w_reviews) < 0
     or greatest(p_w_orders, p_w_recommend, p_w_distance, p_w_reviews) > 100
     or p_w_orders + p_w_recommend + p_w_distance + p_w_reviews = 0 then
    raise exception 'bad_settings' using errcode = '22023';
  end if;
  update core.home_settings set
    featured_mode = p_mode, featured_count = p_count,
    w_orders = p_w_orders, w_recommend = p_w_recommend,
    w_distance = p_w_distance, w_reviews = p_w_reviews,
    updated_at = now()
  where id;
  perform core.audit('home.settings', 'home_settings', 'singleton',
    jsonb_build_object('mode', p_mode, 'count', p_count,
      'weights', jsonb_build_array(p_w_orders, p_w_recommend, p_w_distance, p_w_reviews)));
end;
$$;
