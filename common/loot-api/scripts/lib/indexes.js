// Indexes the API needs on the cloud copy of the data (created by scripts/sync-to-atlas.js).
// Kept small on purpose: free Atlas clusters have limited storage.
export const INDEXES = {
  items: [{ words: 1 }, { chains: 1 }],
  locations: [{ location: "2dsphere" }],
  prices: [
    { itemId: 1, price: 1 },
    { chain: 1, locationKey: 1, itemId: 1 },
    { onSale: 1, chain: 1, locationKey: 1 },
  ],
};
