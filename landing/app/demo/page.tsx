import type { Metadata } from 'next';
import Link from 'next/link';
import { buildMetadata } from '@/lib/seo/metadata';
import './demo.css';

// Trang đích của mã QR trên slide và poster. Đổi video: thay file cùng tên, QR giữ nguyên.
const VIDEO_SRC = '/videos/drugtime-demo.mp4';
const POSTER_SRC = '/videos/drugtime-demo-poster.jpg';

export const metadata: Metadata = {
  ...buildMetadata({
    title: 'Video demo',
    description: 'Xem DrugTime nhắc uống thuốc, cảnh báo tương tác và giúp người thân cùng theo dõi.',
    path: '/demo',
  }),
  robots: { index: false, follow: false },
};

export default function DemoPage() {
  return (
    <section className="section demo">
      <div className="container demo__inner">
        <h1 className="section__title">Xem DrugTime hoạt động</h1>
        <video
          className="demo__video"
          src={VIDEO_SRC}
          poster={POSTER_SRC}
          width={1920}
          height={1080}
          controls
          playsInline
          preload="metadata"
          aria-label="Video demo ứng dụng DrugTime, dài 2 phút 32 giây, có lời dẫn tiếng Việt"
        />
        <p className="demo__links">
          <a href={VIDEO_SRC}>Không xem được? Mở file video</a>
          <Link href="/">Về trang chủ</Link>
        </p>
      </div>
    </section>
  );
}
