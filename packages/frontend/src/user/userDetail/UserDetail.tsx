/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Navigate, useNavigate, useParams,
} from "react-router-dom";
import {
	api, useApi,
} from "../../utils/useApi.ts";
import { TUser } from "../../types/TUser.ts";
import { Card } from "../../components/Card/Card.tsx";
import { useReload } from "../../utils/useReload.ts";
import { Input } from "../../components/Input/Input.tsx";
import { useState } from "preact/hooks";
import { Feedback } from "../../club/shared";
import { Button } from "../../components/Button/Button.tsx";
import {
	Eye, EyeOff,
} from "lucide-preact";
import { TUserUpdate } from "../../types/TUserUpdate.ts";
import { Select } from "../../components/Select/Select.tsx";
import { toast } from "react-toastify";
import {
	EUserStatus, EUserStatusOptions,
} from "../../types/EUserStatus.ts";
import {
	EUserScope, EUserScopeOptions,
} from "../../types/EUserScope.ts";
import { useUser } from "../useUser.tsx";
import { ListUserJourney } from "./ListUserJourney.tsx";
import { ButtonDanger } from "../../components/Button/ButtonDanger.tsx";
import { completeOnboardingStep } from "../../home/onboardingActions.ts";

export function UserDetail() {
	const { id } = useParams();
	const valid = id !== undefined && /^\d+$/.test(id);
	const {
		reload, doReload,
	} = useReload();
	const {
		data, status,
	} = useApi<TUser>(`/users/${id}`, [reload], { if: valid });
	if (!valid || status === 400 || status === 404) {
		return <Navigate to="/not-found" replace/>;
	}
	if (!data) { return <Feedback status={status} retry={doReload}/>; }
	return <UserEditor key={data.id} member={data}/>;
}

function UserEditor({ member }: { member: TUser }) {
	const {
		user: self, fetchUser,
	} = useUser();
	const [userData, setUserData] = useState(member);
	const [password, setPassword] = useState("");
	const [passwordVisible, setPasswordVisible] = useState(false);
	const [confirm, setConfirm] = useState(false);
	const [busy, setBusy] = useState<"save" | "delete">();
	const navigate = useNavigate();
	const ownProfile = member.id === self?.id;

	return (
		<div className={"grid gap-4 sm:gap-6 grid-cols-1 xl:grid-cols-2"}>
			<Card>
				<fieldset disabled={!!busy} className={"grid gap-4 min-w-0 grid-cols-1 sm:grid-cols-2 items-center"}>
					<p className={"text-sm font-medium text-subtext-1"}>Nom de l'utilisateur</p>
					<Input
						placeholder={"Nom d’utilisateur"} value={userData.username} onInput={e => setUserData(prev => ({
							...prev,
							username: e.currentTarget.value,
						}))}
					/>
					<p className={"text-sm font-medium text-subtext-1"}>Fonction</p>
					<Input
						placeholder={"Fonction"}
						value={userData.role ?? ""}
						onInput={e => setUserData(prev => ({
							...prev,
							role: e.currentTarget.value,
						}))}
					/>
					<p className={"text-sm font-medium text-subtext-1"}>Email</p>
					<Input
						placeholder={"Adresse e-mail"} value={userData.email} onInput={e => setUserData(prev => ({
							...prev,
							email: e.currentTarget.value,
						}))}
					/>
					<p className={"text-sm font-medium text-subtext-1"}>Mot de passe</p>
					<Input
						placeholder={"Nouveau mot de passe"}
						type={passwordVisible ? "text" : "password"}
						value={password} onInput={e => setPassword(e.currentTarget.value) }
						rightIcon={
							<button
								type={"button"} className={"icon-control"} aria-label={passwordVisible ? "Masquer le mot de passe" : "Afficher le mot de passe"}
								onClick={() => setPasswordVisible(v => !v)}
							>{ passwordVisible ? <EyeOff/> : <Eye/> }
							</button>
						}
					/>
					<p className={"text-sm font-medium text-subtext-1"}>Rôle</p>
					<Select
						label={"Rôle"}
						value={userData.scope}
						onChange={v => setUserData(prev => ({
							...prev,
							scope: (v ?? "User") as EUserScope,
						}))}
						options={EUserScopeOptions.filter(o => self?.scope === EUserScope.Root || o.value !== EUserScope.Root)}
						default={userData.scope}
					/>
					<p className={"text-sm font-medium text-subtext-1"}>Statut</p>
					<Select
						label={"Statut"}
						value={userData.status}
						onChange={v => setUserData(prev => ({
							...prev,
							status: (v ?? "Enabled") as EUserStatus,
						}))}
						options={EUserStatusOptions}
						default={userData.status}
					/>
				</fieldset>
				<div className={"flex flex-col sm:flex-row gap-3 sm:justify-between mt-4"}>
					<Button
						className={"w-full sm:w-auto"}
						loading={busy === "save"}
						disabled={!!busy || !userData.username.trim() || !userData.email.trim()}
						onClick={() => {
							const data: TUserUpdate = {
								username: userData.username,
								email: userData.email,
								password: password.length !== 0 ? password : undefined,
								status: userData.status,
								scope: userData.scope,
								association: userData.association.id,
								role: userData.role,
							};
							setBusy("save");
							api<TUser>(`/users/${member.id}`, {
								method: "PATCH",
								body: data,
							}).then((res) => {
								setBusy(undefined);
								if (res.status === 200 && res.data) {
									setUserData(res.data);
									setPassword("");
									setPasswordVisible(false);
									if (ownProfile) {
										fetchUser();
										completeOnboardingStep("update_default_user");
									}
									toast.success("Utilisateur mis à jour");
								} else if (res.status === 404) {
									toast(res.message, { type: "warning" });
								} else {
									toast(`Erreur: ${res.message}`, { type: "error" });
								}
							});
						}}
					>
						Sauvegarder
					</Button>
					<ButtonDanger
						className={"w-full sm:w-auto"}
						loading={busy === "delete"}
						disabled={!!busy}
						onClick={() => {
							if (ownProfile) {
								navigate("/account/delete");
								return;
							}
							if (confirm) {
								setBusy("delete");
								api(`/users/${member.id}`, { method: "DELETE" }).then((res) => {
									setBusy(undefined);
									if (res.status === 204) {
										toast("Utilisateur supprimé", { type: "success" });
										navigate("/users");
										setConfirm(false);
									} else {
										toast(res.message, { type: "error" });
									}
								});
							} else {
								setConfirm(true);
								setTimeout(() => {
									setConfirm(false);
								}, 5000);
							}
						}}
					>
						{ ownProfile ? "Supprimer mon compte" : confirm ? "Confirmer" : "Supprimer l'utilisateur" }
					</ButtonDanger>
				</div>
			</Card>
			<ListUserJourney userId={member.id}/>
		</div>
	);
}
