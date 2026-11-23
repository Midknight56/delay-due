export function joinTables<T>(shell: Record<string, T>, app: Record<string, T>, kind: string): Record<string, T> {
  for (const key of Object.keys(app)) {
    if (Object.hasOwn(shell, key)) throw new Error(`Duplicate ${kind}: ${key}`);
  }
  return Object.assign(Object.create(null), shell, app);
}

export function pickTourCopy(shell: Record<string, string>, app: Record<string, string>, card: 1 | 2 | 3, hasModel = false) {
  const get = (appKey: string, shellKey: string) => app[appKey] ?? shell[shellKey] ?? shellKey;
  const title = get(`app.tour.${card}.title`, `tour.${card}.title`);
  if (card === 2) {
    const specific = hasModel ? 'app.tour.2.line_model' : 'app.tour.2.line_none';
    const shellKey = hasModel ? 'tour.2.line_model' : 'tour.2.line_none';
    const line = app[specific] ?? app['app.tour.2.line'] ?? shell[shellKey] ?? shellKey;
    return { title, line };
  }
  return { title, line: get(`app.tour.${card}.line`, `tour.${card}.line`) };
}

type WorkspaceSchema = Record<string, unknown> & {
  properties?: Record<string, unknown>;
  required?: string[];
};

export function joinWorkspaceSchemas(shell: WorkspaceSchema, app: WorkspaceSchema): WorkspaceSchema {
  // Resolve app field definitions in their original file so their references keep the same meaning.
  const appProperties = Object.fromEntries(Object.keys(app.properties ?? {}).map((key) => [
    key, { $ref: `workspace_fields.schema.json#/properties/${key.replaceAll('~', '~0').replaceAll('/', '~1')}` },
  ]));
  return {
    ...shell,
    properties: joinTables(shell.properties ?? {}, appProperties, 'workspace field'),
    required: [...(shell.required ?? []), ...(app.required ?? [])],
    additionalProperties: false,
  };
}
