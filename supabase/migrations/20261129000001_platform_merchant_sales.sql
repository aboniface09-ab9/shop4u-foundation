-- Per-merchant sales summary for the platform owner's /platform/merchants page (29 Nov 2026).
--
-- Platform admins could not see any merchant's orders: orders RLS (orders_isolation) only returns the
-- caller's own tenant's rows, and a platform admin is linked to at most one tenant. Rather than open the
-- orders table itself to platform admins (which would expose every customer's name, email, phone and
-- address across all merchants), this function returns AGGREGATES only: counts, totals and dates per
-- tenant. No customer personal information leaves the database through it.
--
-- "Sales" = orders in status paid or fulfilled. Refunded and cancelled orders are excluded from revenue.

CREATE OR REPLACE FUNCTION public.platform_merchant_sales()
RETURNS TABLE (
  tenant_id            uuid,
  orders_total         bigint,
  orders_pending       bigint,
  orders_paid          bigint,
  orders_refunded      bigint,
  paid_cents           bigint,
  paid_cents_30d       bigint,
  first_order_at       timestamptz,
  last_order_at        timestamptz
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
  IF NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'not authorised' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT o.tenant_id,
         count(*)::bigint,
         count(*) FILTER (WHERE o.status = 'pending')::bigint,
         count(*) FILTER (WHERE o.status IN ('paid', 'fulfilled'))::bigint,
         count(*) FILTER (WHERE o.status = 'refunded')::bigint,
         coalesce(sum(o.total_cents) FILTER (WHERE o.status IN ('paid', 'fulfilled')), 0)::bigint,
         coalesce(sum(o.total_cents) FILTER (WHERE o.status IN ('paid', 'fulfilled')
                                               AND o.created_at >= now() - interval '30 days'), 0)::bigint,
         min(o.created_at),
         max(o.created_at)
    FROM public.orders o
   GROUP BY o.tenant_id;
END;
$$;

REVOKE ALL ON FUNCTION public.platform_merchant_sales() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.platform_merchant_sales() TO authenticated;
