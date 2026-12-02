import LegalPage from '@/components/sections/LegalPage';
import { privacyPolicy } from '@/lib/legal/content';
import { buildMetadata } from '@/lib/seo/metadata';

export const metadata = buildMetadata({ title: privacyPolicy.title, path: '/privacy-policy' });

export default function PrivacyPolicyPage() {
  return (
    <LegalPage title={privacyPolicy.title}>
      <p className="section__lead">Ngày hiệu lực: {privacyPolicy.effectiveDate}</p>
      {privacyPolicy.intro && <p>{privacyPolicy.intro}</p>}
      {privacyPolicy.sections.map((section) => (
        <article key={section.heading}>
          <h2 className="pillar__title" id={section.id}>
            {section.heading}
          </h2>
          {section.paragraphs.map((paragraph, index) => (
            <p key={index}>{paragraph}</p>
          ))}
        </article>
      ))}
    </LegalPage>
  );
}
