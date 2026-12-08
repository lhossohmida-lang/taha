/**
 * المنتجات النموذجية — تظهر ما دام المتجر بلا موديلات.
 *
 * بلا سعر عمداً: لا نخترع أسعاراً. تختفي بمجرّد أن يضيف صاحب الموقع أول
 * موديل، ويمكنه من /admin اعتمادها كموديلات حقيقية وتسعيرها.
 * المعطف منتج واحد بلونين: صورة لكل لون.
 */
const figure = (file, w, h, color) => ({ url: `/sample/${file}.webp`, w, h, color });

const product = (number, fields) => ({
  id: `sample-${number}`,
  price: 0,
  description: '',
  sizes: [],
  colors: fields.figures.map((f) => f.color),
  inStock: true,
  hidden: false,
  order: number,
  images: [],
  pieces: [],
  ...fields,
});

export const SAMPLE_LOOKS = [
  product(1, {
    name: 'فستان عنّابي',
    category: 'فساتين',
    figures: [figure('burgundy', 611, 1531, 'عنّابي')],
  }),
  product(2, {
    name: 'معطف بقلنسوة',
    category: 'معاطف',
    figures: [figure('coat-black', 521, 1517, 'أسود'), figure('coat-brown', 494, 1423, 'بنّي')],
  }),
  product(3, {
    name: 'فستان رمادي',
    category: 'فساتين',
    figures: [figure('grey', 613, 1311, 'رمادي')],
  }),
];
