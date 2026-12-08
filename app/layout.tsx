import type { Metadata } from 'next';
import Link from 'next/link';
import './globals.css';
import { getViewer } from '@/lib/viewer';
import { buildSha, SUBMITTER } from '@/lib/config';
import { logout } from './actions';

export const metadata: Metadata = {
  title: '공정한 퀴즈 대회',
  description: '제한 시간 5분 4지선다 퀴즈 대회',
};

const ROLE_LABEL = { setter: '출제자', player: '응시자' } as const;

export default async function RootLayout({ children }: { children: React.ReactNode }) {
  const viewer = await getViewer();
  return (
    <html lang="ko">
      <body>
        <header className="top">
          <Link href="/" className="brand">
            퀴즈 대회
          </Link>
          <nav>
            {viewer ? (
              <>
                <span className="who">
                  {viewer.displayName}
                  {viewer.role ? ` · ${ROLE_LABEL[viewer.role]}` : ' · 역할 미정'}
                </span>
                <form action={logout}>
                  <button type="submit" data-testid="logout" className="link-button">
                    로그아웃
                  </button>
                </form>
              </>
            ) : (
              <Link href="/login">로그인</Link>
            )}
          </nav>
        </header>
        <main>{children}</main>
        <footer className="bottom">
          <span>
            판 <span data-testid="build-sha">{buildSha()}</span>
          </span>
          <span data-testid="submitter">{SUBMITTER}</span>
        </footer>
      </body>
    </html>
  );
}
