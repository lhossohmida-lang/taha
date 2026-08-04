/** فاصل ذهبي بسيط — عنصر الهوية المتكرّر. */
export default function Ornament({ className = '', tone = 'gold' }) {
  const color = tone === 'gold' ? '#C6A449' : 'currentColor';
  return (
    <div className={`flex items-center justify-center gap-3 ${className}`} aria-hidden="true">
      <span className="h-px w-10 opacity-60" style={{ background: color }} />
      <svg width="10" height="10" viewBox="0 0 10 10" fill="none">
        <path d="M5 0L6.2 3.8L10 5L6.2 6.2L5 10L3.8 6.2L0 5L3.8 3.8L5 0Z" fill={color} />
      </svg>
      <span className="h-px w-10 opacity-60" style={{ background: color }} />
    </div>
  );
}
