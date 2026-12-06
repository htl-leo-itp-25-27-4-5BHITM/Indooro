export type EditorGroup = "editor-base" | "editor-import" | "editor-analysis";
export const EDITOR_GROUPS: Record<EditorGroup, string[]>;
export const EDITOR_GROUP_RANK: Record<EditorGroup, number>;
export function editorChunk(id: string): EditorGroup | undefined;
export const EDITOR_FOUNDATION: string[];
