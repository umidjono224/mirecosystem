-- MIRCAFE ecosystem hardening: cloud projection for local POS sales and a
-- single source of truth for online delivery status.
-- Apply after 20260828_pos_sync_and_stats.sql.

CREATE TABLE IF NOT EXISTS public.pos_sales (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    idempotency_key TEXT NOT NULL UNIQUE,
    local_order_id BIGINT NOT NULL,
    order_type TEXT NOT NULL CHECK (order_type IN ('dine_in', 'online')),
    total_amount BIGINT NOT NULL CHECK (total_amount >= 0),
    payment_method TEXT NOT NULL,
    paid_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    synced_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_pos_sales_paid_at ON public.pos_sales(paid_at DESC);
CREATE INDEX IF NOT EXISTS idx_pos_sales_order_type_paid_at ON public.pos_sales(order_type, paid_at DESC);

ALTER TABLE public.pos_sales ENABLE ROW LEVEL SECURITY;
CREATE POLICY "POS sales service role" ON public.pos_sales
    FOR ALL TO service_role USING (true) WITH CHECK (true);

-- Every web order is an online delivery. The trigger creates the lightweight
-- delivery projection that POS subscribes to; no second frontend write is
-- required and a failed browser request cannot leave a half-created order.
CREATE OR REPLACE FUNCTION public.project_online_order()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    customer_name_value TEXT;
    customer_phone_value TEXT;
BEGIN
    SELECT name, phone_number INTO customer_name_value, customer_phone_value
    FROM public.users WHERE id = NEW.user_id;

    INSERT INTO public.online_orders(
        order_id, customer_name, customer_phone, delivery_address,
        delivery_lat, delivery_lng, order_status, notes
    ) VALUES (
        NEW.id,
        COALESCE(customer_name_value, 'Mijoz'),
        COALESCE(customer_phone_value, ''),
        NEW.address, NEW.address_lat, NEW.address_lng, NEW.status::text, NEW.notes
    )
    ON CONFLICT (order_id) DO UPDATE SET
        customer_name = EXCLUDED.customer_name,
        customer_phone = EXCLUDED.customer_phone,
        delivery_address = EXCLUDED.delivery_address,
        delivery_lat = EXCLUDED.delivery_lat,
        delivery_lng = EXCLUDED.delivery_lng,
        order_status = EXCLUDED.order_status,
        notes = EXCLUDED.notes;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS project_online_order_on_insert ON public.orders;
CREATE TRIGGER project_online_order_on_insert
AFTER INSERT ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.project_online_order();

CREATE OR REPLACE FUNCTION public.sync_online_order_projection_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    UPDATE public.online_orders
    SET order_status = NEW.status::text
    WHERE order_id = NEW.id AND order_status IS DISTINCT FROM NEW.status::text;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_online_order_status_on_update ON public.orders;
CREATE TRIGGER sync_online_order_status_on_update
AFTER UPDATE OF status ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.sync_online_order_projection_status();

-- Old orders are made visible to POS once, without touching the original order
-- data. This is idempotent and may be safely re-run.
INSERT INTO public.online_orders(
    order_id, customer_name, customer_phone, delivery_address,
    delivery_lat, delivery_lng, order_status, notes
)
SELECT o.id, COALESCE(u.name, 'Mijoz'), COALESCE(u.phone_number, ''), o.address,
       o.address_lat, o.address_lng, o.status::text, o.notes
FROM public.orders o
LEFT JOIN public.users u ON u.id = o.user_id
ON CONFLICT (order_id) DO NOTHING;

ALTER TABLE public.orders
    ADD COLUMN IF NOT EXISTS is_online_order BOOLEAN NOT NULL DEFAULT true,
    ADD COLUMN IF NOT EXISTS pos_received_at TIMESTAMP WITH TIME ZONE;

CREATE INDEX IF NOT EXISTS idx_orders_online_created_at
    ON public.orders(is_online_order, created_at DESC);

-- The earlier compatibility migration used false as the legacy default. Keep
-- the explicit web flag above authoritative, while making future web inserts
-- safe when a client omits it.
ALTER TABLE public.orders ALTER COLUMN is_online_order SET DEFAULT true;
