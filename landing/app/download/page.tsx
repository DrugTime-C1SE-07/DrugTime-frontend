import Link from 'next/link';
import StoreButtons from '@/components/ui/StoreButtons';
import { buildMetadata, siteConfig } from '@/lib/seo/metadata';

export const metadata = buildMetadata({
  title: 'Tải ứng dụng',
  description: `Tải ứng dụng DrugTime v${siteConfig.appVersion} cho Android (APK) và iOS (IPA).`,
  path: '/download',
});

export default function DownloadPage() {
  return (
    <section className="section">
      <div className="container legal">
        <h1 className="section__title">Tải ứng dụng DrugTime</h1>
        <p className="section__lead">
          Phiên bản mới nhất <strong>v{siteConfig.appVersion}</strong> đã sẵn sàng cho Android (APK) và iOS (IPA).
          Nhấn vào nền tảng của bạn để tải tệp cài đặt trực tiếp.
        </p>
        <StoreButtons />
        <div>
          <h2>Hướng dẫn cài đặt nhanh</h2>
          <p>
            <strong>Android (.apk):</strong> Mở tệp vừa tải xuống và cho phép cài đặt ứng dụng từ trình duyệt khi thiết
            bị yêu cầu.
          </p>
          <p>
            <strong>iOS (.ipa):</strong> Đây là bản phát hành chưa ký (unsigned IPA), cài đặt bằng{' '}
            <strong>AltStore</strong> hoặc <strong>Sideloadly</strong> từ máy tính.
          </p>
        </div>
        <p className="section__lead">
          Xem ghi chú phát hành và các phiên bản khác tại{' '}
          <a href={siteConfig.links.releases} target="_blank" rel="noopener noreferrer">
            GitHub Releases
          </a>
          . Nếu cần hỗ trợ, vui lòng liên hệ{' '}
          <a href={siteConfig.links.contactEmail}>{siteConfig.links.supportEmail}</a>.
        </p>
        <p>
          <Link href="/">← Quay lại trang chủ</Link>
        </p>
      </div>
    </section>
  );
}
