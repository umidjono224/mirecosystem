-- Reporting reset: retain orders and POS sales, clear only materialized counters.
-- This migration is intentionally explicit and idempotent for a one-time reset.
DELETE FROM public.order_stats;
DELETE FROM public.daily_statistics;
DELETE FROM public.monthly_statistics;
UPDATE public.sync_status
SET status = 'idle', error_details = NULL, updated_at = now()
WHERE source = 'pos';
