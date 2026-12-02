import LegalPage from '@/components/sections/LegalPage';
import { termsOfService } from '@/lib/legal/content';
import { buildMetadata } from '@/lib/seo/metadata';

export const metadata = buildMetadata({ title: termsOfService.title, path: '/terms' });

export default function TermsPage() {
  return (
    <LegalPage title={termsOfService.title}>
      <p className="section__lead">Ngày hiệu lực: {termsOfService.effectiveDate}</p>
      {termsOfService.sections.map((section) => (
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
