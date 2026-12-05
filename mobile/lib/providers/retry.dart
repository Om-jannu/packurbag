/// Riverpod 3 retries a failed provider up to 10 times with growing delays by
/// default. Here a failure is final: the screens offer "Try again", trips
/// refresh in the background from a local cache, and chat has its own
/// backoff. Retrying silently multiplied requests to a sleeping server and
/// kept loading skeletons on screen for about 30 seconds.
Duration? appRetry(int retryCount, Object error) => null;
