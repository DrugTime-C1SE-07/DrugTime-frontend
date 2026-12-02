import Link from 'next/link';
import { buildMetadata, siteConfig } from '@/lib/seo/metadata';

export const metadata = buildMetadata({
  title: 'Tải ứng dụng',
  description: 'DrugTime sắp ra mắt trên App Store (iOS) và Google Play (Android).',
  path: '/download',
});

export default function DownloadPage() {
  return (
    <section className="section">
      <div className="container legal">
        <h1 className="section__title">Tải ứng dụng DrugTime</h1>
        <p className="section__lead">
          Ứng dụng DrugTime đang trong giai đoạn hoàn thiện để phát hành chính thức trên App Store (iOS) và Google Play
          (Android) — <strong>Sắp ra mắt</strong>.
        </p>
        <div className="stores">
          <span className="store store--dark" aria-disabled="true">
            <svg className="store__logo" aria-hidden="true"><use href="#logo-apple" /></svg>
            <span className="store__text"><small>Sắp ra mắt trên </small><strong>App Store</strong></span>
          </span>
          <span className="store store--light" aria-disabled="true">
            <svg className="store__logo" aria-hidden="true"><use href="#logo-google-play" /></svg>
            <span className="store__text"><small>Sắp ra mắt trên </small><strong>Google Play</strong></span>
          </span>
        </div>
        <p className="section__lead">
          Nếu bạn muốn tham gia trải nghiệm sớm hoặc cần hỗ trợ, vui lòng liên hệ{' '}
          <a href={siteConfig.links.contactEmail}>{siteConfig.links.supportEmail}</a>.
        </p>
        <p>
          <Link href="/">← Quay lại trang chủ</Link>
        </p>
      </div>
    </section>
  );
}
