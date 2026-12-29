import { useState } from "preact/hooks";
import {
	Link, useNavigate,
} from "react-router-dom";
import { Button } from "../components/Button/Button";
import {
	Field, problem,
} from "../club/shared";
import { useAuth } from "../auth/context";
import { useUser } from "../user/useUser";
import type { TAuthInfo } from "../auth/types";
import { api } from "../utils/useApi";
import type { Invitation } from "./model";

export function Join({
	proof,
	pass,
	destination,
	signedIn,
	loginOnly = false,
}: {
	proof?: Invitation;
	pass?: string;
	destination: string;
	signedIn?: () => void;
	loginOnly?: boolean;
}) {
	const auth = useAuth();
	const { user } = useUser();
	const navigate = useNavigate();
	const [mode, select] = useState<"register" | "login">();
	const [busy, wait] = useState(false);
	const [error, fail] = useState("");
	const register = mode === "register";
	const sign = pass ? "Créer mon profil" : "Rejoindre le club";
	if (!mode) {
		return (
			<div className="hb-list">
				{ !loginOnly &&
					<Button disabled={auth.loading} onClick={() => select("register")}>
						{ sign }
					</Button> }
				<Button tone="secondary" disabled={auth.loading} onClick={() => select("login")}>
					{ user ? "Changer de compte" : "J’ai déjà un compte" }
				</Button>
			</div>
		);
	}
	return (
		<form
			className="hb-stack"
			onSubmit={async (e) => {
				e.preventDefault();
				if (busy || auth.loading) {
					return;
				}
				const fields = new FormData(e.currentTarget);
				const email = String(fields.get("email") ?? "").trim();
				const password = String(fields.get("password"));
				const username = String(fields.get("username") ?? "").trim();
				if (register && !username) {
					return fail("Choisissez un nom d’utilisateur.");
				}
				fail("");
				wait(true);
				try {
					const result = await api<TAuthInfo>(register ? pass ? "/discovery/signup" : "/auth/signin" : "/auth/login", {
						method: "POST",
						body: register ?
							pass ?
								{
									pass,
									username,
									password,
								} :
								{
									...proof,
									email,
									username,
									password,
								} :
							{
								email,
								password,
							},
						anonymous: true,
					});
					if (!result.data) {
						if (result.status === 409) {
							select("login");
							return fail("Cette adresse a déjà un compte. Connectez-vous pour continuer.");
						}
						if (result.status === 400) {
							return fail("Vérifiez votre adresse et les règles du mot de passe.");
						}
						if ([
							401,
							404,
							410,
						].includes(result.status)) {
							return fail(register ?
								"Cette invitation n’est plus valide. Demandez un nouveau lien au club." :
								"Adresse ou mot de passe incorrect.");
						}
						return fail(problem(result.status));
					}
					const club = await auth.accept(result.data);
					if (proof && club && proof.association !== club) {
						return fail("Ce compte appartient à un autre club. Utilisez le compte correspondant à cette invitation.");
					}
					if (!register && signedIn) {
						signedIn();
					} else {
						navigate(destination, { replace: true });
					}
				} finally {
					wait(false);
				}
			}}
		>
			<h2>{ register ? sign : "Me connecter" }</h2>
			{ user &&
				<small>Votre session avec { user.association.name } restera active jusqu’à la réussite de cette connexion.</small> }
			{ register &&
				<Field name="Nom d’utilisateur">
					<input required name="username" maxLength={50} autoComplete="nickname" />
				</Field> }
			{ (!pass || !register) &&
				<Field name="E-mail">
					<input required name="email" type="email" autoComplete="username" />
				</Field> }
			<Field name="Mot de passe">
				<input
					key={mode}
					required
					name="password"
					type="password"
					minLength={register ? 8 : undefined}
					autoComplete={register ? "new-password" : "current-password"}
				/>
			</Field>
			{ register &&
				<>
					<small>Au moins 8 caractères avec une majuscule, une minuscule et un chiffre.</small>
					<label>
						<input required type="checkbox" />
						J’accepte les{ " " }
						<Link target="_blank" rel="noreferrer" to="/privacy-policy">
							conditions d’utilisation
						</Link>
						.
					</label>
				</> }
			{ error &&
				<p className="text-red" role="alert">
					{ error }
				</p> }
			<Button type="submit" loading={busy} disabled={auth.loading}>
				{ register ? sign : "Se connecter" }
			</Button>
			<Button
				type="button"
				disabled={busy}
				tone="secondary"
				onClick={() => {
					select(undefined);
					fail("");
				}}
			>
				Retour
			</Button>
		</form>
	);
}
