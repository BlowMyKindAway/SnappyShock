import { z } from 'zod';

import type { JsonValue } from './contract.ts';
import { hostMeetsSnapyShockEngine, openChamberEngineMinimum } from './host-version.ts';

const packageEnvelopeSchema = z.union([
  z.object({ snapyshock: z.null() }),
  z.object({ snapyshock: z.object({}).passthrough() }),
]);

const manifestEngineSchema = z.object({ engines: z.object({ snapyshock: z.string() }) });

export type HostTooOld = { ok: false; code: 'host-too-old'; required: string };

const asRecord = (value: JsonValue | undefined): Record<string, JsonValue> | null =>
  typeof value === 'object' && value !== null && !Array.isArray(value) ? (value as Record<string, JsonValue>) : null;

// Packages built for OpenChamber keep the manifest under an `openchamber` key and the version at the top level.
// Read that block as `snapyshock`, and drop `engines.openchamber` so only `engines.snapyshock` sets a host floor.
export const withLegacyOpenChamberEnvelope = (document: JsonValue): JsonValue => {
  const record = asRecord(document);
  if (!record || 'snapyshock' in record) return document;
  const legacy = asRecord(record['openchamber']);
  if (!legacy) return document;
  const { engines, ...block } = legacy;
  const minimum = asRecord(engines)?.['snapyshock'];
  return { ...record, snapyshock: typeof minimum === 'string' ? { ...block, engines: { snapyshock: minimum } } : block };
};

export const inspectManifestDocument = (document: JsonValue, hostVersion: string | undefined): { ok: true; isPackage: boolean } | HostTooOld => {
  const normalized = withLegacyOpenChamberEnvelope(document);
  const envelope = packageEnvelopeSchema.safeParse(normalized);
  if (hostVersion !== undefined) {
    const engine = manifestEngineSchema.safeParse(envelope.success ? envelope.data.snapyshock : normalized);
    const required = engine.success ? openChamberEngineMinimum(engine.data.engines.snapyshock) : null;
    if (required && !hostMeetsSnapyShockEngine(hostVersion, required)) {
      return { ok: false, code: 'host-too-old', required };
    }
  }
  return { ok: true, isPackage: envelope.success };
};
