/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	useEffect,
	useMemo, useState,
} from "preact/hooks";
import {
	useNavigate, useSearchParams,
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

	const token = useMemo(() => params.get("token"), [params]);
	const user = useMemo(() => params.get("user"), [params]);
	const expire = useMemo(() => params.get("expire"), [params]);

	useEffect(() => {
		if (token === null || user === null || expire === null) {
			navigate("/login");
		}
	}, []);
	return (
		<div className={"ride-canvas login-view flex flex-col justify-center items-center min-h-dvh gap-5 py-6 px-4"}>
			<Contours/>
			<Brand/>
			<Card className={"flex flex-col gap-4 w-full max-w-md"}>
				<h1 className={"text-xl font-bold"}>Nouveau mot de passe</h1>
				<p className={"text-sm text-subtext-1 break-words"}>{ user }</p>
				<Input
					value={password}
					type={"password"}
					placeholder={"Mot de passe"}
					onInput={e => setPassword(e.currentTarget.value)}
				/>
				<Input
					value={passwordAgain}
					type={"password"}
					placeholder={"Confirmation du mot de passe"}
					onInput={e => setPasswordAgain(e.currentTarget.value)}
				/>
				{ passwordAgain && passwordAgain !== password && <p role={"alert"} className={"text-red text-sm"}>Les mots de passe ne correspondent pas.</p> }
				<Button
					loading={busy} disabled={!password || password !== passwordAgain}
					onClick={() => {
						setBusy(true);
						api(`/users/password/${user}`, {
							body: {
								new_password: password,
								new_password_confirmation: passwordAgain,
								token: token,
								expire: expire,
							},
							method: "PUT",
						}).then((res) => {
							if (res.status === 200) {
								toast("Mot de passe réinitialisé", { type: "success" });
								navigate("/invite");
							} else {
								toast(res.message, { type: "warning" });
							}
						}).finally(() => setBusy(false));
					}}
				>
					Réinitialiser le mot de passe
				</Button>
			</Card>
			<ThemePicker/>
		</div>
	);
}
