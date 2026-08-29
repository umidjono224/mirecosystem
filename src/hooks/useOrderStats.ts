import { useState, useEffect, useCallback } from 'react';
import { supabase } from '@/integrations/supabase/client';

export interface DailyStats {
  date: string;
  order_count: number;
  total_revenue: number;
}

export interface TotalStats {
  totalOrders: number;
  totalRevenue: number;
  todayOrders: number;
  todayRevenue: number;
  totalUsers: number;
}

export function useOrderStats() {
  const [stats, setStats] = useState<TotalStats>({
    totalOrders: 0,
    totalRevenue: 0,
    todayOrders: 0,
    todayRevenue: 0,
    totalUsers: 0,
  });
  const [loading, setLoading] = useState(true);

  const fetchStats = useCallback(async () => {
    try {
      setLoading(true);
      
      // Use the same aggregate tables as the POS/statistics app.
      const today = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Tashkent' }).format(new Date());
      const { data: dailyData, error: dailyError } = await (supabase.from('daily_statistics' as any) as any).select('*');
      const { data: monthlyData, error: monthlyError } = await (supabase.from('monthly_statistics' as any) as any).select('*');
      
      if (dailyError) console.error('Error fetching daily stats:', dailyError);
      if (monthlyError) console.error('Error fetching monthly stats:', monthlyError);
      
      // Fetch total users count
      const { count: usersCount, error: usersError } = await supabase
        .from('users')
        .select('*', { count: 'exact', head: true });
      
      if (usersError) {
        console.error('Error fetching users count:', usersError);
      }
      
      // Calculate totals
      let totalOrders = 0;
      let totalRevenue = 0;
      let todayOrders = 0;
      let todayRevenue = 0;
      
      for (const stat of dailyData || []) {
        totalOrders += Number(stat.order_count || 0);
        totalRevenue += Number(stat.total_revenue || 0);
        if (stat.date === today) {
          todayOrders = Number(stat.order_count || 0);
          todayRevenue = Number(stat.total_revenue || 0);
        }
      }
      // Monthly rows are the authoritative aggregate when daily rows are archived.
      if (!dailyData?.length && monthlyData?.length) {
        totalOrders = monthlyData.reduce((n: number, s: any) => n + Number(s.order_count || 0), 0);
        totalRevenue = monthlyData.reduce((n: number, s: any) => n + Number(s.total_revenue || 0), 0);
      }
      
      setStats({
        totalOrders,
        totalRevenue,
        todayOrders,
        todayRevenue,
        totalUsers: usersCount || 0,
      });
    } catch (err) {
      console.error('Error in useOrderStats:', err);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchStats();
  }, [fetchStats]);

  return {
    stats,
    loading,
    refetch: fetchStats,
  };
}
