import type { Session } from '@/lib/opencode/model';
import { getSessionMetadata, type SessionMetadataRecord } from '@/lib/sessionReviewMetadata';

type BtwMetadata = {
  kind?: string;
  originalSessionID?: string;
  btwSessionID?: string;
  btwBoundaryMessageID?: string;
  btwPromoted?: boolean;
};

const getSnapyShockMetadata = (metadata: SessionMetadataRecord): BtwMetadata => {
  const value = metadata.snapyshock;
  if (!value || typeof value !== 'object' || Array.isArray(value)) return {};
  // SAFETY: session metadata is persisted, externally writable data; this is
  // its parsing boundary. `BtwMetadata` only declares optional fields and
  // every reader re-validates the field it consumes in `nonEmpty`.
  return value as BtwMetadata;
};

const nonEmpty = (value: string | undefined): string | null =>
  typeof value === 'string' && value.trim().length > 0 ? value : null;

export const getBtwSessionID = (session: Session | null | undefined): string | null =>
  nonEmpty(getSnapyShockMetadata(getSessionMetadata(session)).btwSessionID);

export const wasPromotedBtwSession = (session: Session | null | undefined): boolean =>
  getSnapyShockMetadata(getSessionMetadata(session)).btwPromoted === true;

export const isBtwSession = (session: Session | null | undefined): boolean =>
  getSnapyShockMetadata(getSessionMetadata(session)).kind === 'btw'
  && Boolean(getBtwOriginalSessionID(session));

export const getBtwOriginalSessionID = (session: Session | null | undefined): string | null => {
  const snapyshock = getSnapyShockMetadata(getSessionMetadata(session));
  return snapyshock.kind === 'btw' ? nonEmpty(snapyshock.originalSessionID) : null;
};

export const getBtwBoundaryMessageID = (session: Session | null | undefined): string | null => {
  const snapyshock = getSnapyShockMetadata(getSessionMetadata(session));
  return snapyshock.kind === 'btw' ? nonEmpty(snapyshock.btwBoundaryMessageID) : null;
};

export const withBtwSessionLink = (
  metadata: SessionMetadataRecord,
  btwSessionID: string,
): SessionMetadataRecord => ({
  ...metadata,
  snapyshock: {
    ...getSnapyShockMetadata(metadata),
    btwSessionID,
  },
});

export const withBtwSessionMarker = (
  metadata: SessionMetadataRecord,
  originalSessionID: string,
  boundaryMessageID: string | null,
): SessionMetadataRecord => {
  const snapyshock: BtwMetadata = { kind: 'btw', originalSessionID };
  if (boundaryMessageID) snapyshock.btwBoundaryMessageID = boundaryMessageID;
  return { ...metadata, snapyshock };
};

export const withoutBtwSessionMarker = (metadata: SessionMetadataRecord): SessionMetadataRecord => {
  const snapyshock = getSnapyShockMetadata(metadata);
  if (snapyshock.kind !== 'btw') return metadata;
  const rest: BtwMetadata = { ...snapyshock };
  delete rest.kind;
  delete rest.originalSessionID;
  delete rest.btwBoundaryMessageID;
  rest.btwPromoted = true;
  return { ...metadata, snapyshock: rest };
};

export const withoutBtwSessionLink = (
  metadata: SessionMetadataRecord,
  btwSessionID: string,
): SessionMetadataRecord => {
  const snapyshock = getSnapyShockMetadata(metadata);
  if (snapyshock.btwSessionID !== btwSessionID) return metadata;
  const rest: BtwMetadata = { ...snapyshock };
  delete rest.btwSessionID;
  const next: SessionMetadataRecord = { ...metadata };
  if (Object.keys(rest).length > 0) {
    next.snapyshock = rest;
  } else {
    delete next.snapyshock;
  }
  return next;
};
