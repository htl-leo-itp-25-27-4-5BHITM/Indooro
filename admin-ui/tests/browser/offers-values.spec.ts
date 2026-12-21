import { expect, test } from "@playwright/test";

// Offers have no view-only role (other roles get "forbidden"). A withdrawn offer is the row nobody can open in the
// edit form, so every value has to be readable in the table itself.
const offer = {
  id: "offer-1", storeId: "store-1", productId: 42, productKey: null, productName: "Apfel", regularPrice: 1.5,
  label: "Wochenangebot", offerPrice: 1.19, validFrom: "2026-12-07", validTo: "2026-12-13", placementLayoutCode: "520/2/1/1",
  routeStop: false, status: "WITHDRAWN", state: "WITHDRAWN", warnings: [], updatedAt: "2026-12-07T09:00:00Z"
};

for (const width of [390, 700, 900, 1280]) {
  test(`offer values stay readable without the edit form at ${width} px`, async ({ page }) => {
    await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "m-1", username: "manager", email: null, role: "store-manager", scope: { storeId: "store-1" } } }));
    await page.route("**/api/stores/store-1", (route) => route.fulfill({ json: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" } }));
    await page.route("**/api/stores/store-1/offers**", (route) => route.fulfill({ json: { content: [offer], page: 0, size: 50, totalElements: 1 } }));
    await page.setViewportSize({ width, height: 900 });
    await page.goto("/admin/next/stores/offers/?storeId=store-1");

    const row = page.getByRole("row").filter({ hasText: "Wochenangebot" });
    await expect(row.getByRole("button", { name: /bearbeiten/ })).toBeDisabled();
    // innerText holds only what is rendered, so a hidden column does not count and a doubled value shows up twice.
    const text = (await row.innerText()).replace(/\s+/g, " ");
    for (const value of ["Wochenangebot", "Apfel", "1,19 €", "07.12.2026 bis 13.12.2026", "520/2/1/1", "Zurückgezogen"]) {
      expect(text.split(value).length - 1, `${value} in "${text}"`).toBe(1);
    }
  });
}
