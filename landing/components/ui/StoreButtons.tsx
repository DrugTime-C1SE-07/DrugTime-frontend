import Link from 'next/link';
import { siteConfig } from '@/lib/seo/metadata';

type Props = { center?: boolean; onDark?: boolean };

export default function StoreButtons({ center = false, onDark = false }: Props) {
  const cls = ['stores', center && 'stores--center', onDark && 'stores--on-dark'].filter(Boolean).join(' ');
  return (
    <div className={cls}>
      <Link className="store store--dark shine" href={siteConfig.links.download} data-magnetic>
        <svg className="store__logo" aria-hidden="true"><use href="#logo-apple" /></svg>
        <span className="store__text"><small>Sắp ra mắt trên </small><strong>App Store</strong></span>
      </Link>
      <Link className="store store--light shine" href={siteConfig.links.download} data-magnetic>
        <svg className="store__logo" aria-hidden="true"><use href="#logo-google-play" /></svg>
        <span className="store__text"><small>Sắp ra mắt trên </small><strong>Google Play</strong></span>
      </Link>
    </div>
  );
}
