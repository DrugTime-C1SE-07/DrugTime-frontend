import { describe, expect, it } from "vitest";
import {
  DEFAULT_ANDROID_DOWNLOAD_URL,
  DEFAULT_APP_VERSION,
  DEFAULT_IOS_DOWNLOAD_URL,
  DEFAULT_RELEASES_URL,
  getDownloadConfig,
  resolveAppVersion,
  resolveDownloadUrl,
} from "./config";

describe("download config", () => {
  it("returns default GitHub Release v1.0.1 URLs when env vars are unset", () => {
    const cfg = getDownloadConfig({});
    expect(cfg.version).toBe(DEFAULT_APP_VERSION);
    expect(cfg.androidUrl).toBe(DEFAULT_ANDROID_DOWNLOAD_URL);
    expect(cfg.iosUrl).toBe(DEFAULT_IOS_DOWNLOAD_URL);
    expect(cfg.releasesUrl).toBe(DEFAULT_RELEASES_URL);
  });

  it("accepts valid http/https overrides from env vars", () => {
    const cfg = getDownloadConfig({
      NEXT_PUBLIC_APP_VERSION: " 1.2.0 ",
      NEXT_PUBLIC_ANDROID_DOWNLOAD_URL: " https://example.com/drugtime-1.2.0.apk ",
      NEXT_PUBLIC_IOS_DOWNLOAD_URL: "http://example.com/drugtime-1.2.0.ipa",
      NEXT_PUBLIC_RELEASES_URL: "https://example.com/releases",
    });

    expect(cfg.version).toBe("1.2.0");
    expect(cfg.androidUrl).toBe("https://example.com/drugtime-1.2.0.apk");
    expect(cfg.iosUrl).toBe("http://example.com/drugtime-1.2.0.ipa");
    expect(cfg.releasesUrl).toBe("https://example.com/releases");
  });

  it.each([
    ["undefined", undefined],
    ["empty string", ""],
    ["whitespace only", "   "],
    ["relative path", "/download/app.apk"],
    ["malformed string", "not a url"],
    ["javascript scheme", "javascript:alert(1)"],
    ["data scheme", "data:text/html,<script>alert(1)</script>"],
    ["ftp scheme", "ftp://example.com/drugtime.apk"],
  ])("rejects invalid URL (%s) and falls back safely", (_label, badValue) => {
    expect(resolveDownloadUrl(badValue, DEFAULT_ANDROID_DOWNLOAD_URL)).toBe(
      DEFAULT_ANDROID_DOWNLOAD_URL,
    );
  });

  it("falls back to default version when version env is empty or whitespace", () => {
    expect(resolveAppVersion(undefined)).toBe(DEFAULT_APP_VERSION);
    expect(resolveAppVersion("")).toBe(DEFAULT_APP_VERSION);
    expect(resolveAppVersion("   ")).toBe(DEFAULT_APP_VERSION);
  });
});
