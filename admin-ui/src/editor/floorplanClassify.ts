import type { Rectangle } from "./floorplanImport";

export type ProposalKind = "shelf" | "wall" | "counter" | "cooler" | "freezer" | "checkout" | "entrance" | "ignore";
export const PROPOSAL_KINDS: readonly ProposalKind[] = ["shelf", "wall", "counter", "cooler", "freezer", "checkout", "entrance", "ignore"];

export interface LayerRule { kind: ProposalKind; pattern: string }
export interface Classification { kind: ProposalKind; rule: string; reason?: "NOT_RECTANGLE" | "SIZE_OUT_OF_RANGE" | "LAYER_IGNORED" }
export interface CompiledRule { kind: ProposalKind; pattern: string; regex: RegExp }

/**
 * Default layer table (German and English). The first matching rule wins, so the specific kinds come before the
 * generic shelf pattern: "Tiefkühlregal" must not become a shelf and "Tiefkühlung" must not become a cooler.
 */
export const DEFAULT_LAYER_RULES: LayerRule[] = [
  { kind: "freezer", pattern: "tiefk|freezer" },
  { kind: "cooler", pattern: "k(ü|ue)hl|cooler|fridge" },
  { kind: "checkout", pattern: "kasse|checkout|cashier" },
  { kind: "entrance", pattern: "eingang|entrance|door|tür" },
  { kind: "wall", pattern: "wand|wände|wall|mauer" },
  { kind: "shelf", pattern: "regal|gondel|shelf|rack" },
  { kind: "ignore", pattern: "ignor|hidden|dim|bema|text|grid|hatch" },
];

export const MAX_PATTERN_LENGTH = 200;
const MAX_LAYER_LENGTH = 300;

export function compileLayerRules(rules: LayerRule[]): { rules: CompiledRule[]; errors: Array<{ index: number; message: string }> } {
  const compiled: CompiledRule[] = [];
  const errors: Array<{ index: number; message: string }> = [];
  rules.forEach((rule, index) => {
    if (rule.pattern.length > MAX_PATTERN_LENGTH) {
      errors.push({ index, message: `Regel ${index + 1}: Der Ausdruck ist länger als ${MAX_PATTERN_LENGTH} Zeichen.` });
      return;
    }
    if (!rule.pattern) return;
    try {
      compiled.push({ kind: rule.kind, pattern: rule.pattern, regex: new RegExp(rule.pattern, "iu") });
    } catch {
      errors.push({ index, message: `Regel ${index + 1}: Der Ausdruck „${rule.pattern}“ ist ungültig.` });
    }
  });
  return { rules: compiled, errors };
}

/** Design decision 5. Colour, fill and stroke are never inputs. Sizes are in metres. */
export function classifyShape(rect: Rectangle | null, layer: string, rules: CompiledRule[]): Classification {
  if (!rect) return { kind: "ignore", rule: "shape:not-rectangle", reason: "NOT_RECTANGLE" };
  const name = layer.slice(0, MAX_LAYER_LENGTH);
  if (name) {
    for (const rule of rules) {
      if (rule.regex.test(name)) {
        return rule.kind === "ignore" ? { kind: "ignore", rule: "layer:ignore", reason: "LAYER_IGNORED" } : { kind: rule.kind, rule: `layer:${rule.kind}` };
      }
    }
  }
  const long = Math.max(rect.width, rect.height);
  const short = Math.min(rect.width, rect.height);
  if (long >= 8 && short <= 0.5) return { kind: "wall", rule: "size:wall" };
  if (long >= 1 && long <= 30 && short >= 0.3 && short <= 1.5) return { kind: "shelf", rule: "size:shelf" };
  return { kind: "ignore", rule: "size:ignore", reason: "SIZE_OUT_OF_RANGE" };
}
