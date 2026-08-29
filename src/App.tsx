import { useEffect } from "react";
import { Toaster } from "@/components/ui/toaster";
import { Toaster as Sonner } from "@/components/ui/sonner";
import { TooltipProvider } from "@/components/ui/tooltip";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { BrowserRouter, Routes, Route, useLocation } from "react-router-dom";
import { UserProvider, useUser } from "@/hooks/useUser";
import { initTelegramWebApp } from "@/lib/telegram";
import NotificationToast from "@/components/NotificationToast";
import PushNotificationPrompt from "@/components/PushNotificationPrompt";
import IOSInstallPrompt from "@/components/IOSInstallPrompt";
import Register from "./pages/Register";
import Menu from "./pages/Menu";
import Orders from "./pages/Orders";
import Profile from "./pages/Profile";
import Help from "./pages/Help";
import Admin from "./pages/Admin";
import NotFound from "./pages/NotFound";

const queryClient = new QueryClient();

function AppContent() {
  const { user, loading, isRegistered } = useUser();
  const location = useLocation();

  // Initialize Telegram WebApp on mount
  useEffect(() => {
    initTelegramWebApp();
  }, []);

  // Show loading only on initial load, not during registration
  if (loading && !isRegistered) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-background">
        <div className="text-center">
          <div className="w-16 h-16 mx-auto mb-4 rounded-full bg-fire animate-pulse" />
          <p className="text-muted-foreground">Yuklanmoqda...</p>
        </div>
      </div>
    );
  }

  // The admin login is independent of a customer registration on this device.
  // Otherwise a fresh Vercel browser is trapped on the registration screen and
  // can never reach /admin.
  if (!isRegistered && location.pathname !== "/admin") {
    return <Register />;
  }

  return (
    <>
      <NotificationToast userId={user?.id} />
      <PushNotificationPrompt userId={user?.id} />
      <IOSInstallPrompt />
      <Routes>
        <Route path="/" element={<Menu />} />
        <Route path="/orders" element={<Orders />} />
        <Route path="/profile" element={<Profile />} />
        <Route path="/help" element={<Help />} />
        <Route path="/admin" element={<Admin />} />
        <Route path="*" element={<NotFound />} />
      </Routes>
    </>
  );
}

const App = () => (
  <QueryClientProvider client={queryClient}>
    <TooltipProvider>
      <Toaster />
      <Sonner />
      <BrowserRouter>
        <UserProvider>
          <AppContent />
        </UserProvider>
      </BrowserRouter>
    </TooltipProvider>
  </QueryClientProvider>
);

export default App;
