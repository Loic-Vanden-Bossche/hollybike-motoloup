import type { ComponentChildren } from "preact";
import {
	useId, useState,
} from "preact/hooks";
import {
	ImageOff, UserRound,
} from "lucide-preact";
import { clsx } from "clsx";
import defaultAvatar from "../../../app/assets/images/placeholder_profile_picture.jpg";
import { useUser } from "../user/useUser";
import type { TEvent } from "../types/TEvent";
import {
	helmetMatrix, sourceFor,
} from "./artwork";
import { useTheme } from "./context";

export function useImageSource(...sources: (string | undefined)[]) {
	const [failed, setFailed] = useState<string[]>([]);
	const src = sourceFor(sources, failed);
	return {
		src,
		"data-pending": "",
		onLoad: (e: Event) => (e.currentTarget as HTMLImageElement).removeAttribute("data-pending"),
		onError: () => { if (src) { setFailed(list => [...list, src]); } },
	};
}

// Uploaded images are always shown as supplied. Only the missing or broken
// state draws from the club palette.
export function Picture({
	src, alt, className, loading, fallback,
}: {
	src?: string;
	alt: string;
	className: string;
	loading?: "lazy";
	fallback?: ComponentChildren
}) {
	const image = useImageSource(src);
	if (!image.src) {
		return fallback ??
			<span role="img" aria-label={`${alt} · Image indisponible`} className={clsx(className, "club-art grid place-items-center")}>
				<ImageOff aria-hidden size={28}/>
			</span>;
	}
	return <img key={image.src} {...image} className={className} loading={loading} alt={alt}/>;
}

// Keep the filter and its target together. Instances can coexist even when
// the same journey appears in several steps with different preview sources.
export function Illustration({
	image, matrices, className, alt, lazy,
}: {
	image: ReturnType<typeof useImageSource>;
	matrices?: Record<string, string>;
	className: string;
	alt: string;
	lazy?: boolean
}) {
	const id = useId();
	return (
		<>
			{ matrices &&
				<svg className="absolute" width="0" height="0" aria-hidden>
					<filter id={id} style="color-interpolation-filters:sRGB">
						{ Object.entries(matrices).map(([name, values]) => <feColorMatrix key={name} type="matrix" values={values}/>) }
					</filter>
				</svg> }
			<img
				key={image.src} {...image}
				style={matrices ? { filter: `url(#${id})` } : undefined}
				className={className} alt={alt}
				loading={lazy ? "lazy" : undefined} decoding="async"
			/>
		</>
	);
}

function Helmet({ size }: { size: string }) {
	const {
		dark, palette,
	} = useTheme();
	const colors = palette.maps?.[dark ? "dark" : "light"];
	const image = useImageSource(defaultAvatar);
	const alt = "Photo de profil par défaut";
	return image.src ?
		<Illustration image={image} alt={alt} className={size} matrices={colors && { helmet: helmetMatrix(colors, dark) }}/> :
		<span className={clsx(size, "club-art grid place-items-center")} role="img" aria-label={alt}>
			<UserRound size={55} strokeWidth={1.6} aria-hidden />
		</span>;
}

export function ProfilePhoto({ src }: { src?: string }) {
	const size = "rounded-full object-cover size-24";
	return <Picture src={src} alt="Ma photo de profil" className={size} fallback={<Helmet size={size}/>}/>;
}

export function EventCover({
	event, className,
}: {
	event: TEvent;
	className: string
}) {
	const { palette } = useTheme();
	const club = useUser().user?.association;
	const image = useImageSource(event.image, club?.id === event.association.id ? club.brand?.images?.eventCover : undefined);
	if (image.src) { return <img key={image.src} {...image} className={className} alt=""/>; }
	if (!palette.maps) { return null; }
	return (
		<svg className={clsx(className, "club-art")} viewBox="0 0 640 120" preserveAspectRatio="xMidYMid slice" aria-hidden>
			<circle cx="376" cy="45" r="20" fill="rgb(var(--color-copper))" />
			<path d="M0 5 88 64 145 33 170 46 243 4 315 56 332 46 395 68 464 18 564 62 640 9V120H0Z" fill="currentColor" opacity=".38" />
			<path d="M172 46 243 4 300 45 255 25 245 33 229 22Z" fill="rgb(var(--color-mantle))" />
			<path d="M0 16 127 72 170 57 195 61 264 35 342 71 389 54 409 58 476 23 509 41 640 14V120H0Z" fill="currentColor" opacity=".62" />
			<path d="M0 24Q142 85 329 76T640 30V120H0Z" fill="rgb(var(--color-base))" />
			<path d="M260 120C270 95 388 98 352 89S298 82 345 76C324 81 351 82 371 89S313 107 306 120Z" fill="rgb(var(--color-copper))" />
			<path d="M0 38Q168 112 247 93L189 120H0ZM640 52Q415 94 384 113L401 120H640Z" fill="currentColor" opacity=".46" />
		</svg>
	);
}
