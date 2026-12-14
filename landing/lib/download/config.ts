export const DEFAULT_APP_VERSION = "1.0.1";

export const DEFAULT_ANDROID_DOWNLOAD_URL =
  "https://github.com/DrugTime-C1SE-07/DrugTime-frontend/releases/download/1.0.1/drugtime-v1.0.1.apk";

export const DEFAULT_IOS_DOWNLOAD_URL =
  "https://github.com/DrugTime-C1SE-07/DrugTime-frontend/releases/download/1.0.1/drugtime-v1.0.1.ipa";

export const DEFAULT_RELEASES_URL =
  "https://github.com/DrugTime-C1SE-07/DrugTime-frontend/releases/latest";

export type DownloadConfig = {
  version: string;
  androidUrl: string;
  iosUrl: string;
  releasesUrl: string;
};

type DownloadEnv = Readonly<Record<string, string | undefined>>;

/**
 * Chuẩn hóa URL tải ứng dụng từ biến môi trường.
 * Chỉ chấp nhận scheme http/https hợp lệ; mọi giá trị rỗng hoặc không hợp lệ sẽ fallback về URL mặc định.
 */
export function resolveDownloadUrl(raw: string | undefined, fallback: string): string {
  if (!raw) return fallback;
  const trimmed = raw.trim();
  if (!trimmed) return fallback;

  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
      return fallback;
    }
    return parsed.toString();
  } catch {
    return fallback;
  }
}

export function resolveAppVersion(raw: string | undefined, fallback = DEFAULT_APP_VERSION): string {
  if (!raw) return fallback;
  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : fallback;
}

export function getDownloadConfig(env: DownloadEnv = process.env): DownloadConfig {
  return {
    version: resolveAppVersion(env.NEXT_PUBLIC_APP_VERSION, DEFAULT_APP_VERSION),
    androidUrl: resolveDownloadUrl(
      env.NEXT_PUBLIC_ANDROID_DOWNLOAD_URL,
      DEFAULT_ANDROID_DOWNLOAD_URL,
    ),
    iosUrl: resolveDownloadUrl(env.NEXT_PUBLIC_IOS_DOWNLOAD_URL, DEFAULT_IOS_DOWNLOAD_URL),
    releasesUrl: resolveDownloadUrl(env.NEXT_PUBLIC_RELEASES_URL, DEFAULT_RELEASES_URL),
  };
}
