import type { ApiClient } from "./client";
import type { ApiSchemas } from "./types";
import type { OfferStateFilter } from "../offers";

export type Offer = ApiSchemas["OfferResponse"];
export type OfferPage = ApiSchemas["OfferPage"];
export type OfferRequest = ApiSchemas["OfferRequest"];

function base(storeId: string): string {
  return `/api/stores/${encodeURIComponent(storeId)}/offers`;
}

export function offersPath(storeId: string, state: OfferStateFilter = "all", page = 0, size = 50): string {
  const params = new URLSearchParams({ state, page: String(page), size: String(size) });
  return `${base(storeId)}?${params.toString()}`;
}

export function fetchOffers(api: ApiClient, storeId: string, state: OfferStateFilter, page: number, options: { signal?: AbortSignal } = {}): Promise<OfferPage> {
  return api.get<OfferPage>(offersPath(storeId, state, page), { signal: options.signal });
}

export function createOffer(api: ApiClient, storeId: string, request: OfferRequest): Promise<Offer> {
  return api.post<Offer>(base(storeId), request);
}

export function updateOffer(api: ApiClient, storeId: string, offerId: string, request: OfferRequest): Promise<Offer> {
  return api.put<Offer>(`${base(storeId)}/${encodeURIComponent(offerId)}`, request);
}

export function withdrawOffer(api: ApiClient, storeId: string, offerId: string): Promise<Offer> {
  return api.post<Offer>(`${base(storeId)}/${encodeURIComponent(offerId)}/withdraw`, {});
}
