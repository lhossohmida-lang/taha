import Ornament from './Ornament';

/**
 * المرحلة الأولى من تأكيد الطلب — رسالة العربون.
 * لا تُنشأ أي طلبية في هذه المرحلة إطلاقاً.
 */
export default function DepositNotice({ onAccept, onBack }) {
  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="deposit-title"
      className="fixed inset-0 z-50 grid place-items-center bg-black/60 p-4 backdrop-blur-sm"
    >
      <div className="w-full max-w-lg rounded-sm border border-gold/30 bg-ivory p-8 shadow-2xl md:p-10">
        <h2
          id="deposit-title"
          className="text-center font-display text-3xl leading-snug text-ink md:text-4xl"
        >
          سيتم الاتصال بكم لتأكيد الطلبية
        </h2>

        <Ornament className="my-6" />

        <p className="text-center text-sm leading-loose text-muted md:text-base">
          ويتم ذلك عن طريق تسديد مبلغ بسيط من سعر المنتج للتأكّد من جدّيتك في الشراء.
          وللاستفسار أيضاً يمكن الطلب وسنتواصل معكم.
        </p>

        <div className="mt-9 flex flex-col gap-3 sm:flex-row-reverse">
          <button
            type="button"
            onClick={onAccept}
            className="min-h-12 flex-1 rounded-sm bg-gold px-6 text-sm font-semibold text-white transition hover:bg-gold-light"
          >
            موافقة، أكملي الطلب
          </button>
          <button
            type="button"
            onClick={onBack}
            className="min-h-12 flex-1 rounded-sm border border-ink/20 px-6 text-sm text-ink transition hover:border-ink/40"
          >
            رجوع
          </button>
        </div>
      </div>
    </div>
  );
}
