import { Component, createContext, type ContextType, type ReactNode } from "react";

/**
 * Shared failure state of the lazy store-only editor parts (EP-112, design D4). All lazy sites sit in one chunk group, so one
 * failed request rejects every `lazy()` of the group; the editor keeps `failed` and the sites agree through this context.
 */
export const StorePanelsFailure = createContext<{ failed: boolean; report: () => void }>({ failed: false, report: () => undefined });

/** Catches a failed chunk load of one lazy site, reports it to the editor and renders the site's fallback (usually nothing). */
export class StorePanelsBoundary extends Component<{ fallback?: ReactNode; children: ReactNode }, { error: boolean }> {
  static contextType = StorePanelsFailure;
  declare context: ContextType<typeof StorePanelsFailure>;
  state = { error: false };

  static getDerivedStateFromError() {
    return { error: true };
  }

  componentDidCatch() {
    this.context.report();
  }

  render() {
    return this.state.error ? (this.props.fallback ?? null) : this.props.children;
  }
}
