import { BrowserRouter, Routes, Route, Navigate, useLocation, useNavigate } from 'react-router-dom';
import { CartProvider } from './context/CartContext';
import { SessionProvider, useSession } from './context/SessionContext';
import { PosPage } from './pages/PosPage';
import { OrdersPage } from './pages/OrdersPage';
import { SessionsPage } from './pages/SessionsPage';
import { VouchersPage } from './pages/VouchersPage';
import { DashboardPage } from './pages/DashboardPage';
import { SettingsPage } from './pages/SettingsPage';
import { es } from './i18n/es';
import { Button } from '@/components/ui/button';
import { Separator } from '@/components/ui/separator';
import { cn } from '@/lib/utils';
import { Home, ShoppingCart, ClipboardList, Wallet, Ticket, CircleDot, Settings, Clock3, Package, MoreHorizontal } from 'lucide-react';
import { AuthGate } from './components/AuthGate';
import { Sheet, SheetContent, SheetHeader, SheetTitle, SheetDescription, SheetTrigger, SheetClose } from './components/ui/sheet';
import { PendingOperations } from './components/PendingOperations';
import { useAuth } from './context/AuthContext';
import { useState, useEffect } from 'react';
import { recordNavigation } from './utils/diagnostics';
import { AttendanceProvider, useAttendance } from './context/AttendanceContext';
import { attendanceLabels } from './utils/attendance';
import { AttendancePage } from './pages/AttendancePage';
import { AccountPage } from './pages/AccountPage';
import { ProductsPage } from './pages/ProductsPage';

const navItems = [
  { path: '/dashboard', label: es.nav.dashboard || 'Inicio', icon: Home },
  { path: '/', label: es.nav.pos, icon: ShoppingCart },
  { path: '/productos', label: es.nav.products, icon: Package },
  { path: '/orders', label: es.nav.orders, icon: ClipboardList },
  { path: '/caja', label: es.nav.cashRegister, icon: Wallet },
  { path: '/vales', label: es.nav.vouchers, icon: Ticket },
  { path: '/horario', label: 'Horario', icon: Clock3 },
  { path: '/ajustes', label: 'Ajustes', icon: Settings },
];

function Sidebar() {
  const location = useLocation();
  const navigate = useNavigate();
  const { isOpen } = useSession();
  const { user } = useAuth();
  const visibleItems = navItems.filter(item => user.role === 'admin' || !['/dashboard', '/ajustes', '/productos'].includes(item.path));

  return (
    <aside className="hidden xl:flex xl:w-60 flex-col border-r bg-white">
      <div
        className="cursor-pointer px-4 pt-4 pb-2"
        onClick={() => navigate(user.role === 'admin' ? '/dashboard' : '/horario')}
      >
        <img
          src="/logo-myminileo.jpg"
          alt="My mini Leo"
          className="mb-1 h-12 w-auto object-contain"
        />
        <p className="text-xs text-muted-foreground">Punto de Venta</p>
      </div>

      <Separator />

      <nav className="flex flex-1 flex-col gap-1 p-2">
        {visibleItems.map((item) => {
          const active = item.path === '/'
            ? location.pathname === '/'
            : location.pathname.startsWith(item.path);
          const Icon = item.icon;
          return (
            <Button
              key={item.path}
              variant="ghost"
              className={cn(
                'justify-start gap-2',
                active && 'bg-accent text-accent-foreground'
              )}
              onClick={() => navigate(item.path)}
            >
              <Icon className="size-4" />
              {item.label}
            </Button>
          );
        })}
      </nav>

      <Separator />

      <div className="p-3">
        <div className="flex items-center gap-2 text-sm">
          <CircleDot
            className={cn(
              'size-4',
              isOpen ? 'text-success' : 'text-destructive'
            )}
          />
          <span className="text-muted-foreground">
            {isOpen ? 'Caja abierta' : 'Caja cerrada'}
          </span>
        </div>
      </div>
    </aside>
  );
}

function BottomNav({ onLogout, loggingOut }: { onLogout: () => void; loggingOut: boolean }) {
  const location = useLocation();
  const navigate = useNavigate();
  const { isOpen } = useSession();
  const { user } = useAuth();
  const [menuOpen, setMenuOpen] = useState(false);
  const visibleItems = navItems.filter(item => user.role === 'admin' || !['/dashboard', '/ajustes', '/productos'].includes(item.path));
  const primaryItems = ['/', '/orders', '/caja'].map(path => navItems.find(item => item.path === path)!);
  const moreItems = visibleItems.filter(item => !primaryItems.includes(item));
  const isActive = (path: string) => path === '/' ? location.pathname === '/' : location.pathname.startsWith(path);
  const moreActive = moreItems.some(item => isActive(item.path)) || location.pathname === '/mi-cuenta';

  function goTo(path: string) {
    setMenuOpen(false);
    navigate(path);
  }

  return (
    <nav aria-label="Menú principal" className="mml-bottom-nav grid shrink-0 grid-cols-4 border-t bg-white xl:hidden">
      {primaryItems.map((item) => {
        const active = isActive(item.path);
        const Icon = item.icon;
        return (
          <button
            type="button"
            key={item.path}
            aria-current={active ? 'page' : undefined}
            onClick={() => goTo(item.path)}
            className={cn(
              'flex min-h-16 min-w-0 flex-col items-center justify-center gap-1 px-1 py-2 text-xs font-medium transition-colors focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-ring',
              active ? 'bg-accent/15 text-primary' : 'text-muted-foreground'
            )}
          >
            <div className="relative">
              <Icon className="size-5" aria-hidden="true" />
              {item.path === '/caja' && (
                <span aria-label={isOpen ? 'Caja abierta' : 'Caja cerrada'} className={cn(
                  'absolute -right-1 -top-1 size-2 rounded-full',
                  isOpen ? 'bg-success' : 'bg-destructive'
                )} />
              )}
            </div>
            <span className="max-w-full truncate">{item.label}</span>
          </button>
        );
      })}
      <Sheet open={menuOpen} onOpenChange={setMenuOpen}>
        <SheetTrigger className={cn('flex min-h-16 min-w-0 flex-col items-center justify-center gap-1 px-1 py-2 text-xs font-medium focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-ring', moreActive ? 'bg-accent/15 text-primary' : 'text-muted-foreground')}>
          <MoreHorizontal className="size-5" aria-hidden="true" />
          Más
        </SheetTrigger>
        <SheetContent side="bottom" showCloseButton={false} className="max-h-[85dvh] gap-0 overflow-y-auto rounded-t-2xl">
          <SheetHeader className="flex-row items-start justify-between gap-3">
            <div>
              <SheetTitle>Menú de My mini Leo</SheetTitle>
              <SheetDescription>Accede a todas tus secciones.</SheetDescription>
            </div>
            <SheetClose className="min-h-11 rounded-lg px-3 font-medium hover:bg-muted">Cerrar</SheetClose>
          </SheetHeader>
          <div className="grid grid-cols-2 gap-2 px-4 pb-4">
            {moreItems.map(item => {
              const Icon = item.icon;
              return <button type="button" key={item.path} aria-current={isActive(item.path) ? 'page' : undefined} onClick={() => goTo(item.path)} className={cn('flex min-h-14 min-w-0 items-center gap-3 rounded-lg border px-3 py-3 text-left text-sm', isActive(item.path) ? 'border-accent bg-accent/15 font-semibold' : 'hover:bg-muted')}>
                <Icon className="size-5 shrink-0" aria-hidden="true" /><span className="break-words">{item.label}</span>
              </button>;
            })}
          </div>
          <div className="mml-mobile-actions flex flex-col gap-1 border-t p-4 sm:hidden">
            {isOpen && <Button variant="outline" className="min-h-11 justify-start" onClick={() => goTo('/caja?cerrar=1')}><Wallet className="size-4" />Cerrar caja</Button>}
            {user.role === 'admin' && <PendingOperations />}
            <Button variant="ghost" className="min-h-11 justify-start" disabled={loggingOut} onClick={() => { setMenuOpen(false); onLogout(); }}>{loggingOut ? 'Saliendo…' : 'Salir de la sesión'}</Button>
          </div>
        </SheetContent>
      </Sheet>
    </nav>
  );
}

function AppContent() {
  const navigate = useNavigate();
  const location = useLocation();
  useEffect(() => { recordNavigation(location.pathname); }, [location.pathname]);
  const { isOpen, error, refresh } = useSession();
  const { overview } = useAttendance();
  const { user, logout } = useAuth();
  const [logoutError, setLogoutError] = useState('');
  const [loggingOut, setLoggingOut] = useState(false);
  const admin = user.role === 'admin';
  const handleLogout = () => {
    setLoggingOut(true);
    setLogoutError('');
    void logout().catch(error => {
      setLoggingOut(false);
      setLogoutError(error instanceof Error ? error.message : 'No se pudo cerrar la sesión. Reintenta.');
    });
  };
  const employeeStatus = overview?.employees.find(e => e.id === overview.employee.id)?.status;
  return (
    <div className="flex h-dvh w-full flex-col overflow-hidden">
      <header className="mml-app-header flex min-h-12 shrink-0 flex-wrap items-center justify-end gap-1 border-b bg-white px-2 py-1 sm:gap-2 sm:px-3">
        <Button size="sm" variant="ghost" className="mr-auto min-h-11 min-w-0 flex-1 justify-start px-2 sm:flex-none" onClick={() => navigate('/horario')}>
          <Clock3 className="size-4" /><span className="max-w-28 truncate sm:max-w-44">{user.name}</span><span className="hidden text-xs text-muted-foreground min-[375px]:inline">· {admin ? 'Admin' : 'Colaborador'}</span>{employeeStatus && <span className="hidden text-xs text-muted-foreground sm:inline">· {attendanceLabels[employeeStatus]}</span>}
        </Button>
        <Button size="sm" variant="ghost" className="min-h-11 px-2" onClick={() => navigate('/mi-cuenta')}>Mi cuenta</Button>
        <div className="hidden items-center gap-2 sm:flex">
        {isOpen && <Button size="sm" variant="outline" onClick={() => navigate('/caja?cerrar=1')}>
          <Wallet className="size-4" />Cerrar caja
        </Button>}
        {admin && <PendingOperations />}
        <button disabled={loggingOut} className="min-h-11 px-2 text-xs text-muted-foreground hover:text-foreground" onClick={handleLogout}>{loggingOut ? 'Saliendo…' : 'Salir'}</button>
        </div>
      </header>
      {error && <div role="alert" className="max-h-28 shrink-0 overflow-y-auto bg-destructive px-3 py-2 text-sm text-white">{error} <button onClick={() => void refresh()} className="min-h-11 px-2 underline">Reintentar</button></div>}
      {logoutError && <p role="alert" className="bg-red-50 p-2 text-sm text-red-800">{logoutError}</p>}
      <div className="flex min-h-0 flex-1">
      <Sidebar />
      <main className={cn("min-h-0 min-w-0 flex-1 bg-background", location.pathname === "/" ? "overflow-hidden" : "overflow-y-auto")}>
        <Routes>
          <Route path="/dashboard" element={admin ? <DashboardPage onNavigate={(path) => navigate(path)} /> : <Navigate to="/horario" replace />} />
          <Route path="/" element={<PosPage />} />
          <Route path="/productos" element={admin ? <ProductsPage /> : <Navigate to="/horario" replace />} />
          <Route path="/orders" element={<OrdersPage />} />
          <Route path="/caja" element={<SessionsPage />} />
          <Route path="/vales" element={<VouchersPage />} />
          <Route path="/horario" element={<AttendancePage />} />
          <Route path="/mi-cuenta" element={<AccountPage />} />
          <Route path="/ajustes/*" element={admin ? <SettingsPage /> : <Navigate to="/horario" replace />} />
          <Route path="/correos" element={<Navigate to="/ajustes/correos" replace />} />
          <Route path="*" element={<Navigate to={admin ? '/dashboard' : '/horario'} replace />} />
        </Routes>
      </main>
      </div>
      <BottomNav onLogout={handleLogout} loggingOut={loggingOut} />
    </div>
  );
}

export default function App() {
  return (
    <AuthGate><SessionProvider>
      <CartProvider>
        <BrowserRouter>
          <AttendanceProvider><AppContent /></AttendanceProvider>
        </BrowserRouter>
      </CartProvider>
    </SessionProvider></AuthGate>
  );
}
