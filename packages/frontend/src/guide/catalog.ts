import { voyageTopics } from "./voyageTopics";
import { grandTripTopics } from "./grandTripTopics";
import { travelTopics } from "./travelTopics";
import { memberClubTopics } from "./memberClubTopics";
import {
	Article, audiences, platforms, sections,
} from "./model";
import { members } from "./members";
import { ride } from "./ride";
import { web } from "./web";
import { groupTopics } from "./groupTopics";
import { cycleTopics } from "./cycleTopics";
import { dayTopics } from "./dayTopics";
import { coordinationTopics } from "./coordinationTopics";
import { portalTopics } from "./portalTopics";
import { journalTopics } from "./journalTopics";
import { rescueTopics } from "./rescueTopics";
import { colsTopics } from "./colsTopics";
import { loopTopics } from "./loopTopics";
import { workshopTopics } from "./workshopTopics";
import { atelierTopics } from "./atelierTopics";
import { trainingTopics } from "./trainingTopics";
import { seasonTopics } from "./seasonTopics";
import { sportsTopics } from "./sportsTopics";

export const articles = [
	...members,
	...memberClubTopics,
	...ride,
	...rescueTopics,
	...colsTopics,
	...journalTopics,
	...web,
	...groupTopics,
	...cycleTopics,
	...dayTopics,
	...coordinationTopics,
	...portalTopics,
	...loopTopics,
	...workshopTopics,
	...atelierTopics,
	...trainingTopics,
	...seasonTopics,
	...sportsTopics,
	...voyageTopics,
	...grandTripTopics,
	...travelTopics,
];
export const byId = new Map(articles.map(item => [item.id, item]));

const normalize = (value: string) => value.toLowerCase().normalize("NFD")
	.replace(/[\u0300-\u036f]/g, "")
	.replace(/œ/g, "oe")
	.replace(/[^a-z0-9]+/g, " ").trim();

// Prefix matching keeps live input useful without confusing e.g. « connecter »
// and « déconnecter ». Give explicit keywords priority over section labels.
function contains(text: string, word: string) {
	return text.startsWith(word) || text.includes(` ${word}`);
}

const index = articles.map((item) => {
	const title = normalize(item.title);
	const keywords = normalize(item.keywords ?? "");
	const tags = normalize([
		sections[item.section],
		audiences[item.audience],
		platforms[item.platform],
	].join(" "));
	const body = normalize([
		item.intro,
		...item.steps,
		item.tip,
	].join(" "));
	return {
		item,
		title,
		keywords,
		tags,
		body,
	};
});

export function searchArticles(input: string, platform?: string, section?: string): Article[] {
	const query = normalize(input);
	const terms = query.split(" ").filter(word => word.length > 1 && !/^(de|du|un|une|les|le|la|des|mon|ma|mes|au|en|sur|pour|comment|je|avec|et|ne|pas|me|arrive|puis|est|ce|que|qui|se|ou|aux|dans|vous|peux|faire|quoi|quel|quelle)$/.test(word));
	if (query && !terms.length) { terms.push(query); }
	const ranked = [];
	for (const {
		item, title, keywords, tags, body,
	} of index) {
		if (platform && item.platform !== platform || section && item.section !== section) { continue; }
		let score = 0;
		for (const term of terms) {
			const root = term.length > 4 ? term.replace(/s$/, "") : term;
			if (contains(title, root)) {
				score += 8;
			} else if (contains(keywords, root)) {
				score += 5;
			} else if (contains(tags, root)) {
				score += 2;
			} else if (contains(body, root)) {
				score += 1;
			} else {
				score = -1;
				break;
			}
		}
		if (score >= 0) {
			ranked.push({
				item,
				score: query && contains(title, query) ? score + 16 : score,
			});
		}
	}
	return ranked.sort((a, b) => b.score - a.score).map(row => row.item);
}
