'use client';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { Suspense, useState, type ReactNode } from 'react';
import { AppError } from '@/lib/db';
import { ShellProvider } from '@/ui/overlay';
import { SessionGate } from './session';
import { Shell } from './shell';

export function Providers({ children }: { children: ReactNode }) {
  const [client] = useState(() => new QueryClient({ defaultOptions: { queries: { staleTime: 15_000, retry: (n, e) => n < 2 && e instanceof AppError && e.kind === 'offline' } } }));
  return <QueryClientProvider client={client}><ShellProvider><SessionGate><Shell><Suspense>{children}</Suspense></Shell></SessionGate></ShellProvider></QueryClientProvider>;
}
