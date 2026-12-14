import { siteConfig } from '@/lib/seo/metadata';

type Props = { center?: boolean; onDark?: boolean };

export default function StoreButtons({ center = false, onDark = false }: Props) {
  const cls = ['stores', center && 'stores--center', onDark && 'stores--on-dark'].filter(Boolean).join(' ');
  return (
    <div className={cls}>
      <a
        className="store store--dark shine"
        href={siteConfig.links.iosDownload}
        rel="noopener noreferrer"
        data-magnetic
      >
        <svg className="store__logo" aria-hidden="true"><use href="#logo-apple" /></svg>
        <span className="store__text"><small>Tải về cho </small><strong>iOS (IPA)</strong></span>
      </a>
      <a
        className="store store--light shine"
        href={siteConfig.links.androidDownload}
        rel="noopener noreferrer"
        data-magnetic
      >
        <svg className="store__logo" aria-hidden="true"><use href="#logo-google-play" /></svg>
        <span className="store__text"><small>Tải về cho </small><strong>Android (APK)</strong></span>
      </a>
    </div>
  );
}
