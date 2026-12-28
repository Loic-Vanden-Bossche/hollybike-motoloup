/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Brand, Contours,
} from "../theme/Brand.tsx";
import { ThemePicker } from "../theme/ThemePicker.tsx";
import { Card } from "../components/Card/Card.tsx";
import { Link } from "react-router-dom";
import {
	Smartphone, LockKeyhole,
} from "lucide-preact";

export function Invite({ forbidden = false }: { forbidden?: boolean }) {
	const Icon = forbidden ? LockKeyhole : Smartphone;
	return (
		<div className={"ride-canvas login-view flex min-h-dvh items-center justify-center px-4 py-8"}>
			<Contours/>
			<div className={"w-full max-w-md text-center"}>
				<Brand/>
				<Card className={"my-6 flex flex-col gap-5 items-center"}>
					<span className={"empty-icon"}><Icon size={28}/></span>
					<h1 className={"text-2xl"}>{ forbidden ? "Accès restreint" : "Retrouvez votre association" }</h1>
					<p className={"text-subtext-1"}>{ forbidden ?
						"Votre compte ne permet pas d’accéder à cette page. Contactez un administrateur de votre association." :
						"Installez HollyBike sur votre téléphone Android, puis ouvrez à nouveau votre lien d’invitation depuis ce téléphone." }
					</p>
					{ !forbidden &&
						<a
							className={"ui-button ride-primary px-5 py-3 font-semibold w-full"}
							href={"https://play.google.com/store/apps/details?id=com.hollybike.hollybike"}
						>Ouvrir Google Play
						</a> }
					<Link className={"text-blue font-semibold"} to={"/"}>{ forbidden ? "Retour à l’accueil" : "Accéder à mon compte" }</Link>
					<Link className="text-blue font-semibold hover:underline" to={forbidden ? "/guide/web-debut" : "/guide/rejoindre"}>
						{ forbidden ? "Comprendre les accès" : "Comment rejoindre mon club ?" }
					</Link>
				</Card>
				<ThemePicker/>
			</div>
		</div>
	);
}
