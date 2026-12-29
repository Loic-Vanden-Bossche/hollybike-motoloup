import {
	Brand, Contours,
} from "../theme/Brand";
import { ThemePicker } from "../theme/ThemePicker";
import { Card } from "../components/Card/Card";
import {
	Link, useLocation,
} from "react-router-dom";
import {
	LockKeyhole, Mail, UsersRound,
} from "lucide-preact";
import { useState } from "preact/hooks";
import { useApi } from "../utils/useApi";
import { useUser } from "../user/useUser";
import { useTheme } from "../theme/context";
import {
	EUserScope, EUserScopeToString,
} from "../types/EUserScope";
import { Feedback } from "../club/shared";
import {
	afterJoining, invitationFrom,
} from "../portal/model";
import { Join } from "../portal/Join";
import { Discovery } from "../portal/Discovery";
import { Button } from "../components/Button/Button";
import { toast } from "react-toastify";

export function Invite({ forbidden = false }: { forbidden?: boolean }) {
	const {
		search, hash, pathname,
	} = useLocation();
	const params = new URLSearchParams(hash.slice(1));
	const link = params.get("discovery");
	const pass = params.get("pass");
	return (
		<div className="ride-canvas login-view flex min-h-dvh items-center justify-center px-4 py-8">
			<Contours />
			<div className="relative w-full max-w-md">
				<div className="flex justify-center">
					<Brand />
				</div>
				<Card className="my-6 hb-stack hb-enter">
					{ forbidden ?
						<>
							<span className="empty-icon">
								<LockKeyhole size={28} />
							</span>
							<h1 className="text-2xl">Accès restreint</h1>
							<p>Votre compte ne permet pas d’accéder à cette page. Contactez un administrateur de votre association.</p>
							<Link to="/">Retour à l’accueil</Link>
						</> :
						pass || link ?
							<Discovery key={hash} link={link} pass={pass} /> :
							pathname === "/discovery" ?
								<Expired /> :
								<Invitation key={search} search={search} /> }
					<Link className="text-sm hover:underline" to={forbidden ? "/guide/web-debut" : pass || link ? "/guide/pass-decouverte" : "/guide/web-rejoindre"}>
						{ forbidden ? "Comprendre les accès" : "Comment rejoindre mon club ?" }
					</Link>
				</Card>
				<div className="flex justify-center">
					<ThemePicker />
				</div>
			</div>
		</div>
	);
}

export function Expired() {
	return (
		<>
			<span className="hb-chip">
				<Mail />
				Invitation
			</span>
			<h1 className="text-2xl font-bold">Ce lien n’est plus disponible</h1>
			<p>Le lien est incomplet, a expiré ou a été désactivé. Envoyez cette demande à la personne qui vous a invité.</p>
			<p className="hb-item">
				Bonjour, mon lien HollyBike ne fonctionne plus. Pouvez-vous m’envoyer une nouvelle invitation ?
			</p>
			<Button
				onClick={async () => {
					try {
						await navigator.clipboard.writeText("Bonjour, mon lien HollyBike ne fonctionne plus. Pouvez-vous m’envoyer une nouvelle invitation ?");
						toast.success("Demande copiée. Collez-la dans votre conversation avec le club.");
					} catch {
						toast.info("Sélectionnez le texte pour le copier.");
					}
				}}
			>
				Copier la demande
			</Button>
			<Join loginOnly destination="/balades" />
			<Link to="/">Retour à mon espace</Link>
		</>
	);
}

function Invitation({ search }: { search: string }) {
	const proof = invitationFrom(search);
	const destination = afterJoining(search);
	const { user } = useUser();
	const theme = useTheme();
	const [tick, retry] = useState(0);
	const {
		data, status,
	} = useApi<{
		name: string;
		role: EUserScope;
		logo?: string;
		brand?: {
			tagline: string;
			images: { darkLogo?: string }
		};
	}>("/auth/invitation-preview", [tick], {
		method: "POST",
		body: proof,
		if: !!proof,
		anonymous: true,
		parseDates: false,
	});
	if (!proof || [
		400,
		403,
		404,
		410,
	].includes(status)) {
		return <Expired />;
	}
	if (!data) {
		return <Feedback status={status} retry={() => retry(t => t + 1)} />;
	}
	const logo = theme.dark && data.brand?.images.darkLogo || data.logo;
	const member = user?.association.id === proof.association;
	return (
		<>
			<div className="hb-between">
				<span className="hb-chip">
					<UsersRound />
					Adhésion au club
				</span>
				{ logo && <img referrerPolicy="no-referrer" alt="" className="w-14 h-14 object-contain rounded-xl" src={logo} /> }
			</div>
			<div className="hb-list">
				<h1 className="text-2xl font-bold">{ data.name }</h1>
				{ data.brand?.tagline && <p>{ data.brand.tagline }</p> }
				<small>Accès · { EUserScopeToString(data.role) }</small>
				{ destination !== "/balades" && <p>La sortie sera accessible après connexion. L’inscription reste à confirmer.</p> }
			</div>
			{ user && !member &&
				<p className="hb-item">Vous êtes connecté à { user.association.name }. Cette invitation concerne un autre club.</p> }
			{ member ?
				<Link className="ui-button ride-primary px-4 py-3 text-center" to={destination}>
					{ destination === "/balades" ? "Ouvrir mon club" : "Ouvrir la sortie" }
				</Link> :
				<Join destination={destination} proof={proof} /> }
		</>
	);
}
