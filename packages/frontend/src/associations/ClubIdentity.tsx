import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { Button } from "../components/Button/Button";
import { useTheme } from "../theme/context";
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
	club, fallback,
}: {
	club: TAssociation,
	fallback?: preact.ComponentChildren
}) {
	const { dark } = useTheme();
	const url = dark && club.brand?.images?.darkLogo || club.picture || club.brand?.images?.darkLogo;
	const [failed, setFailed] = useState("");
	if (url && failed !== url) {
		return <img className="club-logo" alt={club.name} src={url} onError={() => setFailed(url)}/>;
	}
	return fallback ?? <span className="club-logo">{ club.name.trim().split(/\s+/).slice(0, 2).map(word => word.charAt(0)).join("").toUpperCase() }</span>;
}

export function ClubBanner({ club }: { club: TAssociation }) {
	const src = club.brand?.images?.cover;
	return src ? <img key={src} className="club-cover" src={src} alt="" onError={e => e.currentTarget.hidden = true}/> : null;
}

export function ClubIdentity({
	club, reload,
}: {
	club: TAssociation,
	reload?: () => void
}) {
	const [open, setOpen] = useState(false);
	const { dark } = useTheme();
	const {
		user, fetchUser,
	} = useUser();
	const modal = useRef<HTMLDialogElement>(null);
	const frame = useRef<HTMLIFrameElement>(null);
	useEffect(() => {
		if (!open) { return; }
		const dialog = modal.current!;
		dialog.showModal();
		return () => dialog.close();
	}, [open]);

	function connect() {
		const target = frame.current?.contentWindow as StudioWindow | undefined;
		if (!target?.openClubStudio) { setOpen(false);return; }
		const endpoint = `/associations/${ club.id }/branding`;
		let studio: Studio | undefined;
		target.flutter_inappwebview = {
			async callHandler(channel, command, data) {
				if (channel !== "clubBrand" || frame.current?.contentWindow !== target) { return; }
				if (command === "read") {
					const result = await api<Studio>(endpoint);
					studio = result.data;
					return studio ?? { status: result.status };
				}
				if (command === "save" && studio?.editable && studio.id === club.id) {
					const result = await api<{ revision: number }>(endpoint, {
						method: "PATCH",
						body: data,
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
				if (command === "close") { setOpen(false); }
			},
		};
		target.openClubStudio({
			day: !dark,
			edit: !!reload,
		});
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
			<Button onClick={() => setOpen(true)}>{ reload ? "Personnaliser" : "Voir le club" }</Button>
			{ open &&
				<dialog
					className="club-dialog" ref={modal} aria-label="Identité du club" onCancel={(e) => {
						e.preventDefault();
						const target = frame.current?.contentWindow as StudioWindow | undefined;
						if (target?.clubBack) { target.clubBack(); } else { setOpen(false); }
					}}
				>
					<iframe ref={frame} title="Identité du club" src="/ride-tools/club_brand.html" onLoad={connect}/>
				</dialog> }
		</section>
	);
}
