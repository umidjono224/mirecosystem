-- MIGRATION: Add POS Sync & Statistics Tables
-- This migration adds new tables for POS synchronization, printer jobs, and aggregated statistics

-- 1. SYNC QUEUE — Pending operations from POS to Supabase
CREATE TABLE IF NOT EXISTS public.sync_queue (
    id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    operation TEXT NOT NULL,  -- 'insert', 'update', 'delete'
    table_name TEXT NOT NULL,  -- target table name
    record_id UUID,             -- for update/delete operations
    payload JSONB NOT NULL,     -- the data to sync
    status TEXT NOT NULL DEFAULT 'pending',  -- 'pending', 'synced', 'failed'
    error_message TEXT,         -- if status = 'failed'
    sync_attempt_count INTEGER DEFAULT 0,
    last_sync_attempt TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    synced_at TIMESTAMP WITH TIME ZONE,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    CONSTRAINT sync_queue_status_check CHECK (status IN ('pending', 'synced', 'failed'))
);

CREATE INDEX IF NOT EXISTS idx_sync_queue_status ON public.sync_queue(status);
CREATE INDEX IF NOT EXISTS idx_sync_queue_created_at ON public.sync_queue(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_sync_queue_table_name ON public.sync_queue(table_name);

-- 2. SYNC STATUS — Track last sync time per entity
CREATE TABLE IF NOT EXISTS public.sync_status (
    id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    key TEXT NOT NULL UNIQUE,  -- e.g., 'pos_sales_sync', 'pos_statistics_sync'
    last_synced_at TIMESTAMP WITH TIME ZONE,
    next_sync_scheduled_at TIMESTAMP WITH TIME ZONE,
    status TEXT NOT NULL DEFAULT 'idle',  -- 'idle', 'syncing', 'error'
    error_details TEXT,
    source TEXT NOT NULL DEFAULT 'pos',  -- 'pos', 'web_app', 'statistics'
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_sync_status_key ON public.sync_status(key);
CREATE INDEX IF NOT EXISTS idx_sync_status_source ON public.sync_status(source);

-- 3. PRINTER JOBS — Track kitchen/cashier printer jobs with idempotency
CREATE TABLE IF NOT EXISTS public.printer_jobs (
    id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    job_type TEXT NOT NULL,  -- 'kitchen', 'receipt', 'delivery_note'
    status TEXT NOT NULL DEFAULT 'pending',  -- 'pending', 'printed', 'failed'
    payload JSONB NOT NULL,  -- ticket content
    attempts INTEGER DEFAULT 0,
    last_attempt_at TIMESTAMP WITH TIME ZONE,
    printed_at TIMESTAMP WITH TIME ZONE,
    error_details TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    CONSTRAINT printer_jobs_status_check CHECK (status IN ('pending', 'printed', 'failed')),
    CONSTRAINT printer_jobs_type_check CHECK (job_type IN ('kitchen', 'receipt', 'delivery_note'))
);

CREATE INDEX IF NOT EXISTS idx_printer_jobs_order_id ON public.printer_jobs(order_id);
CREATE INDEX IF NOT EXISTS idx_printer_jobs_status ON public.printer_jobs(status);
CREATE INDEX IF NOT EXISTS idx_printer_jobs_job_type ON public.printer_jobs(job_type);
CREATE INDEX IF NOT EXISTS idx_printer_jobs_created_at ON public.printer_jobs(created_at DESC);
-- PostgreSQL supports a conditional unique *index*, not a conditional UNIQUE constraint.
CREATE UNIQUE INDEX IF NOT EXISTS unique_kitchen_job_per_order
    ON public.printer_jobs(order_id, job_type) WHERE job_type = 'kitchen';

-- 4. POS ORDERS — Local copy of orders synced with timestamp tracking
-- This is metadata for tracking sync state; actual orders in public.orders
CREATE TABLE IF NOT EXISTS public.pos_orders_sync (
    id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE UNIQUE,
    pos_status TEXT,  -- status when synced to POS
    last_synced_at TIMESTAMP WITH TIME ZONE,
    is_synced BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_pos_orders_sync_order_id ON public.pos_orders_sync(order_id);
CREATE INDEX IF NOT EXISTS idx_pos_orders_sync_is_synced ON public.pos_orders_sync(is_synced);

-- 5. DAILY STATISTICS — Aggregated daily sales & order counts
CREATE TABLE IF NOT EXISTS public.daily_statistics (
    id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    date DATE NOT NULL UNIQUE,  -- YYYY-MM-DD (Asia/Tashkent timezone)
    total_sales BIGINT DEFAULT 0,  -- in centimes (UZS * 100)
    order_count INTEGER DEFAULT 0,
    online_order_count INTEGER DEFAULT 0,
    dine_in_order_count INTEGER DEFAULT 0,
    delivered_order_count INTEGER DEFAULT 0,
    cancelled_order_count INTEGER DEFAULT 0,
    average_order_value BIGINT DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_daily_statistics_date ON public.daily_statistics(date DESC);

-- 6. MONTHLY STATISTICS — Aggregated monthly sales & order counts
CREATE TABLE IF NOT EXISTS public.monthly_statistics (
    id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    year_month TEXT NOT NULL UNIQUE,  -- YYYY-MM format
    total_sales BIGINT DEFAULT 0,
    order_count INTEGER DEFAULT 0,
    online_order_count INTEGER DEFAULT 0,
    dine_in_order_count INTEGER DEFAULT 0,
    average_daily_sales BIGINT DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_monthly_statistics_year_month ON public.monthly_statistics(year_month DESC);

-- 7. ONLINE ORDERS STATUS TRACKING — Specifically for tracking online delivery orders
CREATE TABLE IF NOT EXISTS public.online_orders (
    id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE UNIQUE,
    customer_name TEXT NOT NULL,
    customer_phone TEXT NOT NULL,
    delivery_address TEXT NOT NULL,
    delivery_lat DOUBLE PRECISION,
    delivery_lng DOUBLE PRECISION,
    order_status TEXT NOT NULL DEFAULT 'tayyorlanmoqda',  -- mirror of orders.status
    notes TEXT,
    driver_id UUID,  -- for delivery tracking (future)
    estimated_delivery_at TIMESTAMP WITH TIME ZONE,
    actual_delivery_at TIMESTAMP WITH TIME ZONE,
    rating_by_customer INTEGER,  -- 1-5 stars
    feedback TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
    CONSTRAINT order_status_check CHECK (order_status IN ('tayyorlanmoqda', 'yetkazilmoqda', 'yetkazildi', 'bekor_qilingan'))
);

CREATE INDEX IF NOT EXISTS idx_online_orders_order_id ON public.online_orders(order_id);
CREATE INDEX IF NOT EXISTS idx_online_orders_status ON public.online_orders(order_status);
CREATE INDEX IF NOT EXISTS idx_online_orders_created_at ON public.online_orders(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_online_orders_customer_phone ON public.online_orders(customer_phone);

-- 8. Enable RLS on new tables
ALTER TABLE public.sync_queue ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sync_status ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.printer_jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pos_orders_sync ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_statistics ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.monthly_statistics ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.online_orders ENABLE ROW LEVEL SECURITY;

-- 9. RLS POLICIES

-- sync_queue: Only service role can manage (POS backend)
CREATE POLICY "Sync queue - service role only" ON public.sync_queue
    FOR ALL USING (false) WITH CHECK (false);  -- Default deny for now

CREATE POLICY "Sync queue - allow service role via bypass" ON public.sync_queue
    FOR ALL TO service_role USING (true) WITH CHECK (true);

-- sync_status: Only service role
CREATE POLICY "Sync status - service role only" ON public.sync_status
    FOR ALL TO service_role USING (true) WITH CHECK (true);

-- printer_jobs: Service role (POS) can manage, admin can view
CREATE POLICY "Printer jobs - service role" ON public.printer_jobs
    FOR ALL TO service_role USING (true) WITH CHECK (true);

CREATE POLICY "Printer jobs - public view" ON public.printer_jobs
    FOR SELECT USING (true);

-- pos_orders_sync: Service role only
CREATE POLICY "POS orders sync - service role" ON public.pos_orders_sync
    FOR ALL TO service_role USING (true) WITH CHECK (true);

-- daily_statistics: Public read (for admin dashboards)
CREATE POLICY "Daily statistics - public read" ON public.daily_statistics
    FOR SELECT USING (true);

-- monthly_statistics: Public read
CREATE POLICY "Monthly statistics - public read" ON public.monthly_statistics
    FOR SELECT USING (true);

-- online_orders: Public read, service role can manage
CREATE POLICY "Online orders - public read" ON public.online_orders
    FOR SELECT USING (true);

CREATE POLICY "Online orders - service role update" ON public.online_orders
    FOR UPDATE TO service_role USING (true) WITH CHECK (true);

-- 10. Enable Realtime for critical tables
ALTER PUBLICATION supabase_realtime ADD TABLE public.printer_jobs;
ALTER PUBLICATION supabase_realtime ADD TABLE public.online_orders;
ALTER PUBLICATION supabase_realtime ADD TABLE public.daily_statistics;
ALTER PUBLICATION supabase_realtime ADD TABLE public.monthly_statistics;

-- 11. Triggers for updated_at auto-update
CREATE TRIGGER update_sync_queue_updated_at
    BEFORE UPDATE ON public.sync_queue
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_sync_status_updated_at
    BEFORE UPDATE ON public.sync_status
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_printer_jobs_updated_at
    BEFORE UPDATE ON public.printer_jobs
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_pos_orders_sync_updated_at
    BEFORE UPDATE ON public.pos_orders_sync
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_daily_statistics_updated_at
    BEFORE UPDATE ON public.daily_statistics
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_monthly_statistics_updated_at
    BEFORE UPDATE ON public.monthly_statistics
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_online_orders_updated_at
    BEFORE UPDATE ON public.online_orders
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

-- 12. Update orders table with is_online_order flag (if not exists)
-- This allows us to distinguish online vs dine-in orders
ALTER TABLE public.orders 
    ADD COLUMN IF NOT EXISTS is_online_order BOOLEAN DEFAULT false,
    ADD COLUMN IF NOT EXISTS synced_to_pos BOOLEAN DEFAULT false,
    ADD COLUMN IF NOT EXISTS synced_to_pos_at TIMESTAMP WITH TIME ZONE;

-- Index for performance
CREATE INDEX IF NOT EXISTS idx_orders_is_online_order ON public.orders(is_online_order);
CREATE INDEX IF NOT EXISTS idx_orders_synced_to_pos ON public.orders(synced_to_pos);

-- 13. Notes for migration:
-- Old Supabase tables (categories, products, orders, users, promotions, notifications, push_subscriptions)
-- should be migrated as-is. This script ONLY adds new tables.
--
-- Migration path for existing data:
-- 1. Keep old Supabase data intact
-- 2. Export old tables schema to SQL
-- 3. Apply schema to new Supabase project
-- 4. Migrate data with proper ID mapping
-- 5. Apply this new script to add POS tables
-- 6. Update Web App credentials to new project
-- 7. Update POS credentials to new project
