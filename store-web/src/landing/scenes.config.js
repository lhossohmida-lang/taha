/**
 * مصدر الحقيقة الوحيد لمشاهد صفحة الهبوط.
 *
 * المحل متخصّص في منتجين فقط: الحجاب وروب الحجاب.
 * كل النصوص هنا مكتوبة على هذا الأساس — لا عبايات ولا قنادر ولا فساتين.
 *
 * لتبديل أي فيديو: ضع الملف في public/videos بنفس الاسم — لا تعديل كود.
 * إن لم يوجد الفيديو، يُعرض الـposter، وإن لم يوجد يُعرض تدرّج لوني أنيق.
 */

export const SCENES = [
  {
    id: 'hero',
    layout: 'hero',
    video: '/videos/01-hero.mp4',
    poster: '/videos/01-hero.webp',
    gradient: 'linear-gradient(135deg, #2A1F28 0%, #4A3546 45%, #8E6B7C 100%)',
    eyebrow: 'محل طه',
    title: 'حجابكِ وروبكِ',
    subtitle: 'ألبسة نسائية شرعية بخامات مريحة وألوان هادئة — لِطلّةٍ محتشمة كل يوم.',
    cta: { label: 'تسوّقي الآن', href: '/shop' },
  },
  {
    id: 'collections',
    layout: 'categories',
    video: '/videos/02-collections.mp4',
    poster: '/videos/02-collections.webp',
    gradient: 'linear-gradient(135deg, #3A2C38 0%, #6E5566 55%, #A2829F 100%)',
    eyebrow: 'ما نبيعه',
    title: 'ألبسة نسائية شرعية',
    subtitle: 'صنفان فقط، لكن بعناية في الخامة والقَصّة واللون.',
  },
  {
    id: 'craft',
    layout: 'text',
    video: '/videos/03-craft.mp4',
    poster: '/videos/03-craft.webp',
    gradient: 'linear-gradient(135deg, #241B22 0%, #4A3546 50%, #A88732 100%)',
    eyebrow: 'الخامة',
    title: 'قماش يُلبَس طول اليوم',
    subtitle:
      'حجاب لا ينزلق ولا يشفّ، وروب بقَصّة واسعة مريحة وخياطة نظيفة تدوم مع الغسيل.',
  },
  {
    id: 'new',
    layout: 'products',
    video: '/videos/04-products.mp4',
    poster: '/videos/04-products.webp',
    gradient: 'linear-gradient(135deg, #1E1720 0%, #3F2F3C 55%, #8E6B7C 100%)',
    eyebrow: 'الجديد',
    title: 'وصل حديثاً',
    subtitle: 'أحدث الألوان والمقاسات المتوفّرة عندنا.',
  },
  {
    id: 'testimonials',
    layout: 'testimonials',
    video: null,
    poster: '/videos/05-testimonials.webp',
    gradient: 'linear-gradient(135deg, #2B2029 0%, #5A4553 55%, #B59AB2 100%)',
    eyebrow: 'آراء زبوناتنا',
    title: 'ثقةٌ نعتزّ بها',
  },
  {
    id: 'cta',
    layout: 'cta',
    video: '/videos/05-cta.mp4',
    poster: '/videos/05-cta.webp',
    gradient: 'linear-gradient(135deg, #1A1318 0%, #4A3546 50%, #C6A449 130%)',
    eyebrow: 'تواصلي معنا',
    title: 'طلبكِ على بُعد رسالة',
    subtitle: 'اطلبي أونلاين أو راسلينا على واتساب — التوصيل لكل ولايات الجزائر.',
    cta: { label: 'ادخلي المتجر', href: '/shop' },
  },
];

export const TESTIMONIALS = [
  {
    name: 'أمينة — عين التوتة',
    text: 'الحجاب خفيف ولا ينزلق، والقماش راقي فعلاً.',
  },
  {
    name: 'خديجة — عين التوتة',
    text: 'الروب واسع ومريح والخياطة نظيفة، وتعامل محترم من أول كلمة.',
  },
  {
    name: 'سارة — عين التوتة',
    text: 'اللون مطابق للصورة تماماً، ولبسته بكل ارتياح.',
  },
];
