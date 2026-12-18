## Context

`window.confirm` is synchronous, the dialog is asynchronous. 14 files call it from handlers, one of them (`LayoutEditor.tsx`) from keyboard shortcuts that must stay synchronous when no confirmation is needed (deleting a plain POI).

## Decisions

- **D1, promise helper.** `confirmDialog({ title, body?, confirmLabel, cancelLabel?, danger? })` resolves `true` or `false`; call sites stay one line. A host (`ConfirmHost`) is mounted once in the shell. Calls queue. Without a host the answer is `false`: no action runs unconfirmed.
- **D2, native `<dialog>`.** `showModal()` gives focus containment, inert background and Escape. Initial focus is "Abbrechen" for destructive actions and the confirm button otherwise; focus returns to the trigger, or to the button of the row menu when the trigger sat in a menu that has closed.
- **D3, wording.** The old single sentence is split: the question is the title, the consequences are the body. Confirm labels name the action ("Archivieren", "Freigeben"). Question and consequence text are unchanged.
- **D4, sidebar groups.** `navGroups` in `routes.ts` lists the paths per group; the order inside a group is the keyboard order. `staffRoutes` stays the source of role access.
- **D5, current page marker.** Tint, weight 750, a 1 px full ring and a filled 0.45 rem dot. The ring and the dot meet WCAG 1.4.11 (3:1) and the weight difference keeps it from being colour only (1.4.1).
- **D6, reduced motion.** `transition-property` is limited to opacity and colour properties under `prefers-reduced-motion`; animations carry their own reduced variant.
