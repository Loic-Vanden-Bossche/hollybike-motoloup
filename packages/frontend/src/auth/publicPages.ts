// A visit to a shared page must survive expiry of a previous sign-in.
export function isPublicVisit(path: string) {
	return /^\/(?:guide|difficulty|invite|discovery|collection|proche|privacy-policy|change-password)(?:\/|$)/.test(path);
}
