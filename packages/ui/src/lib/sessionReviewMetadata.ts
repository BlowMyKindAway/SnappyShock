import type { Metadata, Session } from '@/lib/opencode/model';

export type SessionMetadataRecord = Metadata;

type SnapyShockMetadata = {
  kind?: 'review';
  originalSessionID?: string;
  reviewSessionID?: string;
};

const isRecord = (value: unknown): value is Record<string, unknown> =>
  Boolean(value && typeof value === 'object' && !Array.isArray(value));

export const getSessionMetadata = (session: Session | null | undefined): SessionMetadataRecord => (
  session?.metadata ?? {}
);

const getSnapyShockMetadata = (metadata: SessionMetadataRecord): SnapyShockMetadata => {
  const value = metadata.snapyshock;
  return isRecord(value) ? value as SnapyShockMetadata : {};
};

export const getReviewSessionID = (session: Session | null | undefined): string | null => {
  const value = getSnapyShockMetadata(getSessionMetadata(session)).reviewSessionID;
  return typeof value === 'string' && value.trim().length > 0 ? value : null;
};

export const getOriginalSessionID = (session: Session | null | undefined): string | null => {
  const value = getSnapyShockMetadata(getSessionMetadata(session)).originalSessionID;
  return typeof value === 'string' && value.trim().length > 0 ? value : null;
};

export const isReviewSession = (session: Session | null | undefined): boolean =>
  getSnapyShockMetadata(getSessionMetadata(session)).kind === 'review' && Boolean(getOriginalSessionID(session));

export const withReviewSessionLink = (
  metadata: SessionMetadataRecord,
  reviewSessionID: string,
): SessionMetadataRecord => {
  const current = getSnapyShockMetadata(metadata);
  return {
    ...metadata,
    snapyshock: {
      ...current,
      reviewSessionID,
    },
  };
};

export const withReviewSessionMarker = (
  metadata: SessionMetadataRecord,
  originalSessionID: string,
): SessionMetadataRecord => {
  const current = getSnapyShockMetadata(metadata);
  return {
    ...metadata,
    snapyshock: {
      ...current,
      kind: 'review' as const,
      originalSessionID,
    },
  };
};

export const withoutReviewSessionLink = (
  metadata: SessionMetadataRecord,
  reviewSessionID: string,
): SessionMetadataRecord => {
  const current = getSnapyShockMetadata(metadata);
  if (current.reviewSessionID !== reviewSessionID) return metadata;

  const restSnapyShock = { ...current };
  delete restSnapyShock.reviewSessionID;
  const next: SessionMetadataRecord = { ...metadata };
  if (Object.keys(restSnapyShock).length > 0) {
    next.snapyshock = restSnapyShock;
  } else {
    delete next.snapyshock;
  }
  return next;
};
