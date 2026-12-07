import { z } from 'zod';
import type { Metadata } from '@/lib/opencode/model';

const snapyshockSchema = z.object({ snapyshock: z.record(z.string(), z.json()) });

const workTitleSchema = z.object({ title: z.string().trim().min(1) });
const userWorkTitleSchema = workTitleSchema.extend({ by: z.literal('user') });

export function carriedWorkTitleOwner(metadata: Metadata | undefined): 'user' | 'agent' {
  const value = userWorkTitleSchema.safeParse(snapyshockSchema.safeParse(metadata).data?.snapyshock.workTitle);
  return value.success ? 'user' : 'agent';
}

export function withUserWorkTitle(metadata: Metadata, title: string): Metadata {
  const namespace = snapyshockSchema.safeParse(metadata).data?.snapyshock ?? {};
  return { ...metadata, snapyshock: { ...namespace, workTitle: { title, by: 'user' } } };
}
