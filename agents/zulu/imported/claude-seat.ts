import type { ModelRuntime } from '@earendil-works/pi-coding-agent';
import type { SessionFactory } from '@github-hostedai/pi-server';

/** Catalog refreshes must resolve the request's SDK model, including after reload. */
export function registerClaudeSeatModel({
  modelRuntime,
  model,
}: {
  modelRuntime: ModelRuntime;
  model: NonNullable<Parameters<SessionFactory>[0]['model']> | null;
}) {
  if (model?.api !== 'claude-agent-sdk') return;
  modelRuntime.registerProvider(model.provider, {
    models: [
      ...modelRuntime
        .getModels(model.provider)
        .filter((entry) => entry.id !== model.id),
      model,
    ],
  });
}
