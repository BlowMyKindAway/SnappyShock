import { z } from 'zod';

import type { JsonValue } from './contract.ts';
import { hostMeetsSnapyShockEngine, openChamberEngineMinimum } from './host-version.ts';

const packageEnvelopeSchema = z.union([
  z.object({ snapyshock: z.null() }),
  z.object({ snapyshock: z.object({}).passthrough() }),
]);

const manifestEngineSchema = z.object({ engines: z.object({ snapyshock: z.string() }) });

export type HostTooOld = { ok: false; code: 'host-too-old'; required: string };

export const inspectManifestDocument = (document: JsonValue, hostVersion: string | undefined): { ok: true; isPackage: boolean } | HostTooOld => {
  const envelope = packageEnvelopeSchema.safeParse(document);
  if (hostVersion !== undefined) {
    const engine = manifestEngineSchema.safeParse(envelope.success ? envelope.data.snapyshock : document);
    const required = engine.success ? openChamberEngineMinimum(engine.data.engines.snapyshock) : null;
    if (required && !hostMeetsSnapyShockEngine(hostVersion, required)) {
      return { ok: false, code: 'host-too-old', required };
    }
  }
  return { ok: true, isPackage: envelope.success };
};
