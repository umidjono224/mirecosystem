-- MIRCAFE destructive reset. Run only when a fresh empty history is required.
-- Apply setup migrations first, then execute this script in Supabase SQL Editor.
DELETE FROM public.printer_jobs;
DELETE FROM public.pos_orders_sync;
DELETE FROM public.sync_queue;
DELETE FROM public.pos_sales;
DELETE FROM public.order_stats;
DELETE FROM public.daily_statistics;
DELETE FROM public.monthly_statistics;
DELETE FROM public.orders;
UPDATE public.sync_status SET status = 'idle', error_details = NULL, updated_at = now() WHERE source = 'pos';
