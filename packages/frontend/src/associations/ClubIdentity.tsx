import { rideToolPath } from "../club/rideToolPath";
import {
	useEffect, useLayoutEffect, useRef, useState,
} from "preact/hooks";
import { Button } from "../components/Button/Button";
import { useTheme } from "../theme/context";
import { useImageSource } from "../theme/Picture";
import type {
	TAssociation, ClubBrand,
} from "../types/TAssociation";
import { useUser } from "../user/useUser";
import { api } from "../utils/useApi";
import { completeOnboardingStep } from "../home/onboardingActions";
import "./clubIdentity.css";

type Studio = {
	id: number,
	name: string,
	editable: boolean,
	brand: ClubBrand
};
type StudioWindow = Window & {
	openClubStudio: (options: {
		day: boolean,
		edit: boolean
	}) => void,
	clubBack: () => void,
	flutter_inappwebview: { callHandler: (channel: string, command: string, data?: unknown) => Promise<unknown> }
};

export function ClubLogo({
	club, fallback, compact,
}: {
	club: TAssociation,
	fallback?: preact.ComponentChildren,
	compact?: boolean
}) {
	const { dark } = useTheme();
	const images = club.brand?.images;
	const light = club.picture || images?.logo;
	const full = dark ? [images?.darkLogo, light] : [light, images?.darkLogo];
	const badge = images?.compactLogo;
	const image = useImageSource(...compact ? [badge, ...full] : [...full, badge]);
	if (image.src) {
		return <img key={image.src} {...image} className="club-logo" alt={club.name}/>;
	}
	return fallback ?? <span className="club-logo">{ club.name.trim().split(/\s+/).slice(0, 2).map(word => word.charAt(0)).join("").toUpperCase() }</span>;
}

export function ClubBanner({
	club, children,
}: {
	club: TAssociation,
	children?: preact.ComponentChildren
}) {
	const image = useImageSource(club.brand?.images?.cover);
	return image.src ? <img key={image.src} {...image} className="club-cover" alt=""/> : children ?? null;
}

export function ClubIdentity({
	club, reload,
}: {
	club: TAssociation,
	reload?: () => void
}) {
	const [phase, setPhase] = useState<"closed" | "loading" | "ready" | "failed">("closed");
	const open = phase !== "closed";
	const { dark } = useTheme();
	const {
		user, fetchUser,
	} = useUser();
	const modal = useRef<HTMLDialogElement>(null);
	const frame = useRef<HTMLIFrameElement>(null);
	useLayoutEffect(() => {
		if (!open) { return; }
		const dialog = modal.current!;
		const trigger = document.activeElement;
		dialog.showModal();
		return () => {
			dialog.close();
			if (trigger instanceof HTMLElement && trigger.isConnected) { trigger.focus({ preventScroll: true }); }
		};
	}, [open]);
	useEffect(() => {
		if (phase !== "loading") { return; }
		const timeout = setTimeout(() => setPhase("failed"), 20000);
		return () => clearTimeout(timeout);
	}, [phase]);

	function back() {
		const target = frame.current?.contentDocument?.defaultView as StudioWindow | undefined;
		if (phase === "ready" && target?.clubBack) { target.clubBack(); } else { setPhase("closed"); }
	}

	function connect() {
		const target = frame.current?.contentDocument?.defaultView as StudioWindow | undefined;
		if (typeof target?.openClubStudio !== "function") { setPhase("failed"); return; }
		const endpoint = `/associations/${ club.id }/branding`;
		let studio: Studio | undefined;
		target.flutter_inappwebview = {
			async callHandler(channel, command, data) {
				if (channel !== "clubBrand" || frame.current?.contentWindow !== target) { return; }
				if (command === "read") {
					const result = await api<Studio>(endpoint, { signal: AbortSignal.timeout?.(20000) });
					if (result.data && result.data.id !== club.id) {
						studio = undefined;
						return { status: 403 };
					}
					studio = result.data;
					return studio ?? { status: result.status };
				}
				if (command === "save" && studio?.editable && studio.id === club.id) {
					const result = await api<{ revision: number }>(endpoint, {
						method: "PATCH",
						body: data,
						signal: AbortSignal.timeout?.(60000),
					});
					if (result.data) {
						studio.brand = data as ClubBrand;
						if (user?.association.id === club.id) {
							void fetchUser();
							completeOnboardingStep("update_association");
						}
						reload?.();
					}
					return result.data ?? { status: result.status };
				}
				if (command === "contact" && (data === "email" || data === "website")) {
					const value = studio?.brand[data];
					if (value && (data === "email" || value.startsWith("https://"))) {
						window.open(data === "email" ? `mailto:${ value}` : value, "_blank", "noopener,noreferrer");
					}
				}
				if (command === "close") { setPhase("closed"); }
			},
		};
		try {
			target.openClubStudio({
				day: !dark,
				edit: !!reload,
			});
			setPhase("ready");
		} catch {
			setPhase("failed");
		}
	}

	return (
		<section className="club-identity ride-hero">
			<ClubBanner club={club}/>
			<ClubLogo club={club}/>
			<div className="min-w-0 flex-1">
				<span className="ride-kicker">{ reload ? "Identité du club" : "Mon club" }</span>
				<p className="font-bold text-xl break-words">{ club.name }</p>
				<p className="text-sm break-words">{ club.brand?.tagline || (reload ? "Logos, photos, couleurs et présentation" : "") }</p>
			</div>
			<Button type="button" onClick={() => setPhase("loading")}>{ reload ? "Personnaliser" : "Voir le club" }</Button>
			{ open &&
				<dialog
					className="club-dialog" ref={modal} aria-label="Identité du club" onCancel={(e) => {
						e.preventDefault();
						back();
					}}
					onClick={(e) => {
						if (e.target === e.currentTarget) { back(); }
					}}
				>
					{ phase !== "ready" &&
						<div className="flex flex-col items-center justify-center h-full gap-4 p-5 text-center text-text">
							{ phase === "loading" ?
								<p role="status">Ouverture de la fiche du club…</p> :
								<>
									<p role="alert">Impossible d’ouvrir la fiche du club.</p>
									<Button onClick={() => setPhase("loading")}>Réessayer</Button>
								</> }
							<Button tone="secondary" onClick={back}>Fermer</Button>
						</div> }
					{ phase !== "failed" &&
						<iframe
							ref={frame} title="Identité du club" src={`${rideToolPath}club_brand.html`} hidden={phase !== "ready"}
							onLoad={connect} onError={() => setPhase("failed")}
						/> }
				</dialog> }
		</section>
	);
}
