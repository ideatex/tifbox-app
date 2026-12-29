'use client';
import { Button, Empty } from '@/ui/controls';
export default function PageError({ reset }: { error: Error; reset: () => void }) {
  return <Empty title="This page stopped working"><Button look="primary" onClick={reset}>Try again</Button></Empty>;
}
