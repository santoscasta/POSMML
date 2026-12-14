import { PRODUCT_BY_BARCODE_QUERY } from '../graphql/products';
import type { Product, ProductVariant } from '../types/product';
import { shopifyGraphQL } from './graphqlClient';
import { nextCursor, type Connection } from './shopifyPagination';

export type ScanProduct = Pick<Product, 'id' | 'title' | 'featuredImage' | 'status'>;

type BarcodeMatch = { product: ScanProduct; variant: ProductVariant };
type VariantResponse = { productVariants: Connection<ProductVariant & { product: ScanProduct }> };

export async function findBarcodeMatches(barcode: string, products: Product[]): Promise<BarcodeMatch[]> {
  const matches = new Map<string, BarcodeMatch>();
  const collectMatch = (product: ScanProduct, variant: ProductVariant) => {
    if (product.status === 'ACTIVE' && (variant.barcode === barcode || variant.sku === barcode)) {
      matches.set(variant.id, { product, variant });
    }
  };

  for (const product of products) {
    for (const variant of product.variants) collectMatch(product, variant);
  }
  if (matches.size > 0) return [...matches.values()];

  const value = JSON.stringify(barcode);
  const cursors = new Set<string>();
  let after: string | null = null;
  do {
    const { productVariants } = await shopifyGraphQL<VariantResponse>(PRODUCT_BY_BARCODE_QUERY, {
      barcode: `product_status:ACTIVE AND (barcode:${value} OR sku:${value})`,
      after,
    });
    for (const { node } of productVariants.edges) collectMatch(node.product, node);
    if (matches.size > 1) break;
    after = nextCursor(productVariants, cursors);
  } while (after);

  return [...matches.values()];
}
