import { useState } from "preact/hooks";
import { toast } from "react-toastify";
import defaultProfilePicture from "../../../app/assets/images/placeholder_profile_picture.jpg";
import { useUser } from "../user/useUser";
import { Button } from "../components/Button/Button";
import {
	apiRaw, api,
} from "../utils/useApi";
import {
	Field, problem,
} from "../club/shared";

export function MyProfile() {
	const {
		user, fetchUser,
	} = useUser();
	const [busy, wait] = useState(false);
	if (!user) { return null; }
	return (
		<div className="hb-stack">
			<div className="hb-item">
				<img
					src={user.profile_picture || defaultProfilePicture}
					className="rounded-full object-cover size-24"
					alt={user.profile_picture ? "Ma photo de profil" : "Photo de profil par défaut"}
				/>
				<form
					className="hb-stack"
					onSubmit={async (e) => {
						e.preventDefault();
						const form = e.currentTarget;
						const fd = new FormData(form);
						wait(true);
						const result = await apiRaw("/users/me/profile-picture", undefined, {
							method: "POST",
							body: fd,
						});
						if (result.status === 200) {
							await fetchUser();
							form.reset();
							toast.success("Photo mise à jour");
						} else { toast.error(problem(result.status)); }
						wait(false);
					}}
				>
					<Field name="Photo de profil">
						<input type="file" accept="image/jpeg,image/png,image/webp" name="image" required />
					</Field>
					<div>
						<Button tone="secondary" type="submit" disabled={busy}>
							Changer la photo
						</Button>
					</div>
				</form>
			</div>
			<form
				className="hb-stack"
				onSubmit={async (e) => {
					e.preventDefault();
					const fd = new FormData(e.currentTarget);
					const username = String(fd.get("username")).trim();
					if (!username) { return toast.error("Indiquez un nom."); }
					wait(true);
					const result = await api("/users/me", {
						method: "PATCH",
						body: {
							username,
							role: String(fd.get("role")).trim(),
						},
					});
					if (result.status === 200) {
						await fetchUser();
						toast.success("Profil mis à jour");
					} else { toast.error(problem(result.status)); }
					wait(false);
				}}
			>
				<div className="hb-grid">
					<Field name="Nom d’utilisateur">
						<input
							name="username"
							required
							maxLength={1000}
							defaultValue={user.username}
							autoComplete="username"
						/>
					</Field>
					<Field name="Fonction dans l’association">
						<input name="role" maxLength={255} defaultValue={user.role ?? ""} />
					</Field>
				</div>
				<small>{ user.email } · La fonction affichée ne modifie aucun droit d’accès.</small>
				<div>
					<Button disabled={busy} type="submit">
						Enregistrer mon profil
					</Button>
				</div>
			</form>
			<details className="hb-item">
				<summary className="cursor-pointer font-semibold">Modifier mon mot de passe</summary>
				<form
					className="hb-stack mt-3"
					onSubmit={async (e) => {
						e.preventDefault();
						const form = e.currentTarget;
						const fields = new FormData(form);
						if (fields.get("new_password") !== fields.get("new_password_again")) { return toast.error("La confirmation est différente."); }
						wait(true);
						const result = await api("/users/me", {
							method: "PATCH",
							body: Object.fromEntries(fields.entries()),
							retryIfUnauthorized: false,
						});
						if (result.status === 200) {
							form.reset();
							toast.success("Mot de passe mis à jour");
						} else {
							toast.error(result.status === 401 ?
								"Mot de passe actuel incorrect ou session expirée." :
								result.status === 400 ?
									result.message :
									problem(result.status));
						}
						wait(false);
					}}
				>
					<Field name="Mot de passe actuel">
						<input type="password" autoComplete="current-password" required name="old_password" />
					</Field>
					<Field name="Nouveau mot de passe">
						<input type="password" autoComplete="new-password" required name="new_password" />
					</Field>
					<Field name="Confirmation">
						<input type="password" autoComplete="new-password" required name="new_password_again" />
					</Field>
					<div>
						<Button disabled={busy} type="submit">
							Modifier mon mot de passe
						</Button>
					</div>
				</form>
			</details>
		</div>
	);
}
