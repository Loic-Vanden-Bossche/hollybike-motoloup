/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	useCallback, useEffect, useState,
} from "preact/hooks";
import {
	Eye, EyeOff,
} from "lucide-preact";
import {
	Brand, Contours,
} from "../theme/Brand.tsx";
import { ThemePicker } from "../theme/ThemePicker.tsx";
import { useAuth } from "./context.tsx";
import {
	Link,
	useLocation,
	useNavigate,
} from "react-router-dom";
import { Input } from "../components/Input/Input.tsx";
import { Button } from "../components/Button/Button.tsx";
import { Card } from "../components/Card/Card.tsx";
import { Modal } from "../components/Modal/Modal.tsx";
import { api } from "../utils/useApi.ts";
import { toast } from "react-toastify";
import success = toast.success;

export default function () {
	const [email, setEmail] = useState("");
	const [password, setPassword] = useState("");
	const [showPassword, setShowPassword] = useState(false);
	const [visible, setVisible] = useState(false);
	const [forgotMail, setForgotMail] = useState("");

	const auth = useAuth();
	const location = useLocation();

	const login = useCallback(() => {
		auth.login({
			email: email,
			password: password,
		});
	}, [
		email,
		password,
		auth,
	]);

	const navigate = useNavigate();
	const redirectPath = useCallback(() => {
		const params = new URLSearchParams(location.search);
		const redirect = params.get("redirect");

		if (redirect === null || !redirect.startsWith("/")) {
			return "/";
		}

		return redirect;
	}, [location.search]);

	useEffect(() => {
		if (auth.isLoggedIn) {
			navigate(redirectPath(), { replace: true });
		}
	}, [
		auth.isLoggedIn,
		navigate,
		redirectPath,
	]);

	return (
		<div className={"login-view ride-canvas w-full h-full flex justify-center bg-mantle relative overflow-y-auto"}>
			<Contours/>
			<form onSubmit={(e) => { e.preventDefault(); login(); }} className={"relative z-10 w-full max-w-md mx-4 my-auto py-5"}>
				<div className={"mb-6 flex justify-center"}><Brand/></div>
				<Card className={"flex flex-col items-center gap-5 p-6 sm:p-10"}>
					<div className={"w-full"}>
						<h1 className={"text-2xl font-bold tracking-tight"}>Connexion</h1>
						<p className={"text-subtext-0 text-sm mt-1"}>Connectez-vous à votre espace de gestion</p>
					</div>

					<div className={"flex flex-col gap-4 w-full"}>
						<div className={"flex flex-col gap-1.5"}>
							<label className={"text-sm font-medium text-subtext-1"} htmlFor={"login-email"}>E-mail</label>
							<Input
								id={"login-email"}
								type={"email"}
								placeholder="votre@email.fr"
								value={email}
								onInput={e => setEmail(e.currentTarget.value)}
							/>
						</div>
						<div className={"flex flex-col gap-1.5"}>
							<label className={"text-sm font-medium text-subtext-1"} htmlFor={"login-password"}>Mot de passe</label>
							<Input
								id={"login-password"} type={showPassword ? "text" : "password"}
								rightIcon={
									<button
										type={"button"} className={"flex items-center justify-center h-full w-7"}
										aria-label={showPassword ? "Masquer le mot de passe" : "Afficher le mot de passe"}
										onClick={() => setShowPassword(value => !value)}
									>
										{ showPassword ? <EyeOff size={18}/> : <Eye size={18}/> }
									</button>
								}
								placeholder="Votre mot de passe"
								value={password}
								onInput={e => setPassword(e.currentTarget.value)}
							/>
						</div>
					</div>

					<Button
						className={"w-full justify-center"}
						type={"submit"}
					>
						Se connecter
					</Button>

					<button
						className={"text-sm text-teal font-semibold hover:underline"}
						type={"button"} onClick={() => setVisible(true)}
					>
						Mot de passe oublié ?
					</button>
					<Link
						className={"text-xs text-subtext-0 hover:text-text transition-colors"}
						to={"/privacy-policy"}
					>
						CGU et confidentialité
					</Link>
				</Card>
				<div className={"mt-4 flex justify-center"}><ThemePicker/></div>
			</form>

			<Modal visible={visible} setVisible={setVisible} title={"Mot de passe oublié"}>
				<div className={"flex flex-col gap-6"}>
					<p className={"text-sm text-subtext-0"}>
						Entrez votre adresse email pour recevoir un lien de réinitialisation.
					</p>
					<div className={"flex flex-col gap-1.5"}>
						<label className={"text-sm font-medium text-subtext-1"}>Email</label>
						<Input value={forgotMail} onInput={e => setForgotMail(e.currentTarget.value)} placeholder={"votre@email.fr"}/>
					</div>
					<Button
						className={"w-full justify-center"}
						onClick={
							() => api(`/users/password/${forgotMail}/send`, { method: "POST" }).then((res) => {
								if (res.status === 200) {
									success("Mail envoyé");
									setVisible(false);
								} else {
									toast(res.message, { type: "error" });
								}
							})
						}
						disabled={forgotMail === ""}
					>
						Envoyer le mail
					</Button>
				</div>
			</Modal>
		</div>
	);
}
