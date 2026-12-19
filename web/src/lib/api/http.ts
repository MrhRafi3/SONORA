export type ApiProviderId = 'audius' | 'internet_archive' | 'lrclib';

export class ApiError extends Error {
	readonly providerId: ApiProviderId;
	readonly statusCode?: number;
	readonly isNetworkError: boolean;
	readonly isRateLimited: boolean;

	constructor(
		providerId: ApiProviderId,
		message: string,
		options?: {
			statusCode?: number;
			isNetworkError?: boolean;
			isRateLimited?: boolean;
		}
	) {
		super(message);
		this.name = 'ApiError';
		this.providerId = providerId;
		this.statusCode = options?.statusCode;
		this.isNetworkError = options?.isNetworkError ?? false;
		this.isRateLimited = options?.isRateLimited ?? false;
	}
}

export interface FetchJsonOptions {
	providerId: ApiProviderId;
	timeoutMs: number;
	fetchImpl?: typeof fetch;
	providerLabel?: string;
}

/**
 * Fetches JSON using native `fetch` with an AbortController timeout and
 * CORS-safe headers (no custom User-Agent).
 */
export async function fetchJson<T = unknown>(
	url: string,
	{ providerId, timeoutMs, fetchImpl = fetch, providerLabel }: FetchJsonOptions
): Promise<T> {
	const label = providerLabel ?? providerId;
	const controller = new AbortController();
	const timer = setTimeout(() => controller.abort(), timeoutMs);

	try {
		const response = await fetchImpl(url, {
			method: 'GET',
			headers: { Accept: 'application/json' },
			signal: controller.signal
		});

		if (response.status === 429) {
			throw new ApiError(providerId, `${label} rate limit reached. Please try again shortly.`, {
				statusCode: 429,
				isRateLimited: true
			});
		}

		if (!response.ok) {
			throw new ApiError(providerId, `${label} returned HTTP ${response.status}.`, {
				statusCode: response.status,
				isNetworkError: response.status >= 500
			});
		}

		try {
			return (await response.json()) as T;
		} catch {
			throw new ApiError(providerId, `Malformed JSON response from ${label}.`);
		}
	} catch (error) {
		if (error instanceof ApiError) {
			throw error;
		}
		if (error instanceof DOMException && error.name === 'AbortError') {
			throw new ApiError(providerId, `${label} request timed out.`, { isNetworkError: true });
		}
		if (error instanceof Error && error.name === 'AbortError') {
			throw new ApiError(providerId, `${label} request timed out.`, { isNetworkError: true });
		}
		throw new ApiError(providerId, `${label} connection failed.`, { isNetworkError: true });
	} finally {
		clearTimeout(timer);
	}
}
