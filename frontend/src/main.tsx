import React from 'react';
import ReactDOM from 'react-dom/client';
import { QueryClientProvider } from '@tanstack/react-query';
import { BrowserRouter } from 'react-router-dom';
import { App } from '@/app/App';
import { createAppQueryClient } from '@/shared/api/queryClient';
import { persistSession } from '@/shared/auth/session';
import { AuthProvider } from '@/app/providers/AuthProvider';
import { I18nProvider } from '@/app/providers/I18nProvider';
import { ThemeProvider } from '@/app/providers/ThemeProvider';
import '@/shared/styles/globals.css';
import '@/shared/styles/portals.css';

// Team logout returns here through Keycloak. Clear this origin's stored panel session.
if (document.cookie.split('; ').includes('gradian_logout=team')) {
  persistSession(null);
  document.cookie = 'gradian_logout=; Max-Age=0; Path=/; SameSite=Lax';
}

const queryClient = createAppQueryClient();

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <QueryClientProvider client={queryClient}>
      <I18nProvider>
        <ThemeProvider>
          <AuthProvider>
            <BrowserRouter>
              <App />
            </BrowserRouter>
          </AuthProvider>
        </ThemeProvider>
      </I18nProvider>
    </QueryClientProvider>
  </React.StrictMode>,
);
