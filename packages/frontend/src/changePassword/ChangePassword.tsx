/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { useState } from "preact/hooks";
import {
	Link, useNavigate, useSearchParams,
} from "react-router-dom";
import {
	Brand, Contours,
} from "../theme/Brand.tsx";
import { ThemePicker } from "../theme/ThemePicker.tsx";
import { Input } from "../components/Input/Input.tsx";
import { Button } from "../components/Button/Button.tsx";
import { Card } from "../components/Card/Card.tsx";
import { api } from "../utils/useApi.ts";
import { toast } from "react-toastify";

export function ChangePassword() {
	const [busy, setBusy] = useState(false);
	const [password, setPassword] = useState("");
	const [passwordAgain, setPasswordAgain] = useState("");
	const [params] = useSearchParams();
	const navigate = useNavigate();

	const token = params.get("token");
	const user = params.get("user");
	const expire = params.get("expire");
	const validLink = token && user && expire;
	const mismatch = !!passwordAgain && passwordAgain !== password;
	const [error, setError] = useState("");
	const feedback = mismatch ? "Les mots de passe ne correspondent pas." : error;

	return (
		<div className={"ride-canvas login-view flex flex-col justify-center items-center min-h-dvh gap-5 py-6 px-4"}>
			<Contours/>
			<Brand/>
			<Card className={"flex flex-col gap-4 w-full max-w-md"}>
				<h1 className={"text-xl font-bold"}>Nouveau mot de passe</h1>
				{ !validLink ?
					<p role={"alert"}>Ce lien est incomplet. Demandez un nouveau lien depuis « Mot de passe oublié ».</p> :
					<form
						className={"flex flex-col gap-4"} onSubmit={async (event) => {
							event.preventDefault();
							if (busy || !password || !passwordAgain || mismatch) { return; }
							setBusy(true);
							setError("");
							const res = await api(`/users/password/${ encodeURIComponent(user)}`, {
								body: {
									new_password: password,
									new_password_confirmation: passwordAgain,
									token,
									expire,
								},
								method: "PUT",
								retryIfUnauthorized: false,
							});
							setBusy(false);
							if (res.status === 200) {
								toast.success("Mot de passe réinitialisé. Vous pouvez vous connecter.");
								navigate("/login", { replace: true });
							} else {
								setError(res.status === -1 ? "Connexion interrompue. Réessayez." :
									"Réinitialisation impossible. Vérifiez le mot de passe ou demandez un nouveau lien.");
							}
						}}
					>
						<p className={"text-sm text-subtext-1 break-words"}>{ user }</p>
						<label className={"flex flex-col gap-1.5 text-sm"}>Mot de passe
							<Input
								required autoComplete={"new-password"} value={password}
								type={"password"} onInput={e => setPassword(e.currentTarget.value)}
							/>
						</label>
						<label className={"flex flex-col gap-1.5 text-sm"}>Confirmation du mot de passe
							<Input
								required autoComplete={"new-password"} value={passwordAgain}
								type={"password"} onInput={e => setPasswordAgain(e.currentTarget.value)}
							/>
						</label>
						{ feedback && <p role={"alert"} className={"text-red text-sm"}>{ feedback }</p> }
						<Button type={"submit"} loading={busy} disabled={mismatch}>Réinitialiser le mot de passe</Button>
					</form> }
				<Link className={"text-center text-teal font-semibold py-2"} to={"/login"} replace>Retour à la connexion</Link>
			</Card>
			<ThemePicker/>
		</div>
	);
}
