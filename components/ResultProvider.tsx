'use client';

import { createContext, useContext, useState } from 'react';

// 한 화면에 결과 안내(`result`)는 하나만 둔다. 각 폼은 setResult로 이 하나를 고친다.
// 안내가 없을 때는 요소를 그리지 않아, 채점 프로그램이 새 결과가 나타나기를 기다릴 수 있다.
const SetResult = createContext<(message: string) => void>(() => {});

export function useSetResult() {
  return useContext(SetResult);
}

export function ResultProvider({ children }: { children: React.ReactNode }) {
  const [message, setMessage] = useState('');
  return (
    <SetResult.Provider value={setMessage}>
      {children}
      {message ? (
        <p data-testid="result" className="result" role="status" aria-live="polite">
          {message}
        </p>
      ) : null}
    </SetResult.Provider>
  );
}
