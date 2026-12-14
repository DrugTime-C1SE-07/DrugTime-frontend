import { describe, expect, it } from "vitest";
import { legalContactEmail, legalEffectiveDate, privacyPolicy, termsOfService } from "./content";
import { siteConfig } from "../seo/metadata";

describe("Landing metadata & legal content", () => {
  it("uses official DrugTime contact email and /download route without placeholder links", () => {
    const serialized = JSON.stringify(siteConfig);
    expect(serialized).not.toContain("freefire");
    expect(serialized).not.toContain("phucnguyenngoc2005");
    expect(siteConfig.links.download).toBe("/download");
    expect(siteConfig.links.androidDownload).toMatch(/^https:\/\/.+\.apk$/);
    expect(siteConfig.links.iosDownload).toMatch(/^https:\/\/.+\.ipa$/);
    expect(siteConfig.links.releases).toMatch(/^https:\/\/github\.com\/DrugTime-C1SE-07\/DrugTime-frontend\/releases/);
    expect(siteConfig.appVersion).toBeTruthy();
    expect(siteConfig.links.contactEmail).toBe("mailto:drugtime@gmail.com");
    expect(siteConfig.links.supportEmail).toBe("drugtime@gmail.com");
  });

  it("publishes complete privacy policy including #dong-y section and contact email", () => {
    expect(privacyPolicy.effectiveDate).toBe(legalEffectiveDate);
    expect(privacyPolicy.sections).toHaveLength(9);
    const consentSection = privacyPolicy.sections.find((s) => s.id === "dong-y");
    expect(consentSection?.heading).toContain("Dùng dữ liệu vào việc gì");
    const lastSectionText = privacyPolicy.sections[8].paragraphs.join(" ");
    expect(lastSectionText).toContain(legalContactEmail);
  });

  it("publishes complete terms of service synced with mobile legal_texts", () => {
    expect(termsOfService.effectiveDate).toBe(legalEffectiveDate);
    expect(termsOfService.sections).toHaveLength(10);
    expect(termsOfService.sections[1].paragraphs.join(" ")).toContain("chưa đủ dữ liệu để kiểm tra");
    expect(termsOfService.sections[9].paragraphs.join(" ")).toContain(legalContactEmail);
  });
});
