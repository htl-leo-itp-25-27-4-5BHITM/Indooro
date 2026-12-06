export type FieldErrors = Record<string, string[]>;

/** Id of the element that holds the message of one field. */
export function errorId(formId: string, name: string): string { return `${formId}-${name}-error`; }

/** Input attributes: stable input id, and aria-invalid plus aria-describedby only for a field with errors. */
export function fieldProps(formId: string, name: string, errors: FieldErrors) {
  const invalid = (errors[name]?.length ?? 0) > 0;
  return { id: `${formId}-${name}`, "aria-invalid": invalid ? true : undefined, "aria-describedby": invalid ? errorId(formId, name) : undefined } as const;
}

/** Focus the first field marked invalid in document order; returns whether one was found. */
export function focusFirstInvalid(root: ParentNode | null): boolean {
  const field = root?.querySelector<HTMLElement>('[aria-invalid="true"]');
  field?.focus();
  return !!field;
}
