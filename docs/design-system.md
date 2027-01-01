# HollyBike design system · Virage

Virage takes its cues from mountain passes. A summit and a sunrise identify the app, and fine contour lines sit behind the interface. Keep the centre of each card quiet so dates, routes and distances are easy to scan. Use Inter for both platforms, with compact bold headings, normal body text and tabular digits for times and amounts.

## Day and night

Use the paired values in `packages/frontend/src/theme/palette.ts` and `packages/app/lib/theme/holly_theme.dart`. The web chart options and CSS variables come from the same palette. In Flutter the historical `primary` field is the page background.

| Role | Web token | Flutter field | Day | Night |
|---|---|---|---|---|
| Page | base | primary | `#eff5f4` | `#0a151c` |
| Card | mantle | primaryContainer | `#ffffff` | `#13252e` |
| Deep layer | crust | surface | `#e0ebea` | `#060f15` |
| Heading and body | text | onPrimary | `#132e36` | `#ecf7f6` |
| Supporting text | subtext-0 | onPrimaryContainer | `#48616a` | `#a7bfc3` |
| Brand, links, selection and live ride | teal | secondary | `#00695f` | `#55e1c3` |
| Primary action | copper | copper | `#b04416` | `#ff9456` |
| Action label | --on-action | onCopper / onSecondary | `#ffffff` | `#0a151c` |
| Scheduled ride / route | sapphire | HollyTheme.scheduled | `#215fad` | `#90bfff` |
| Photos | mauve | HollyTheme.gallery | `#72569e` | `#c5afff` |
| Pending / budget | yellow | tertiary | `#a45108` | `#ffc071` |
| Cancellation / error | red | error | `#bc3049` | `#ff899a` |

- Use copper for the main action in each task, such as joining a ride, publishing it or saving a form. Give supporting actions like refresh a teal outline. Keep destructive actions red. In Flutter use FilledButton, ElevatedButton or GlassFab and the RideColors extension for custom surfaces. The legacy Tailwind `blue` utilities alias teal. Use sapphire for a planned ride, muted ink for a completed ride and a text label alongside each status colour.
- Use 20–24 px corners for panels, 14 px for actions and a 10–14% ink border. Cards use about 90% opacity to keep contours subtle. Keep labels opaque. Check contrast against the actual surface in both modes.
- Use the three settings **Clair**, **Sombre**, **Système** in that order. Start with the system preference and store overrides on the current device. Keep transitions brief (220 ms) and honour reduced motion.
- Use `Brand` and `Contours` on the web, `HollyBrand` and `RideBackdrop` on mobile. Application launcher icons are separate assets.

## Android forms and navigation

- Use [RideTabs](../packages/app/lib/ui/widgets/bar/ride_tabs.dart) for sibling pages. Supply icons for short groups such as **Séances du club**, **Défis**, **Récit de saison**. Wide labels and longer groups scroll. Keep chips for filters and choices within a page.
- Use [RideSheetForm](../packages/app/lib/ui/widgets/modal/ride_sheet.dart) inside `showRideSheet`. The sheet handles the keyboard inset and the form owns the scrolling area and footer. Place `Form` outside `RideSheetForm` so validation sees all fields. Protect a remote save with `UnsavedChanges`, disable drag while editing and keep the draft open on failure.
- Standard Flutter fields inherit [glassInputTheme](../packages/app/lib/ui/widgets/inputs/glass_input_decoration.dart). Use [GlassPickerField](../packages/app/lib/ui/widgets/inputs/glass_picker_field.dart) for dates and times, and [RideChoiceField](../packages/app/lib/ui/widgets/inputs/ride_choice_field.dart) for single selections. Pass a null callback to disable a choice. A nullable key can represent a named choice such as **Sans prestation**. Closing the sheet preserves the original choice.
- Test at 320 logical pixels with 150% text and a keyboard. Check that the current value, errors, close control and save action stay reachable. See the [challenge flow](medias/defis-du-club.webp) and the [control tests](../packages/app/test/ride_controls_test.dart).

## Club colors

The table above describes the Virage defaults. With a custom palette, use the resolved [Flutter scheme](../packages/app/lib/theme/club_palette.dart) and [shared web and studio palette](../packages/app/assets/ride_map/club_palette.js). The API stores the original choices and provides day and night seeds. A single valid seed supplies both roles. Preserve the seed hue when enhancing a low-saturation color. Two achromatic seeds remain achromatic. Keep near-neutral grays subtle. Match surface luminance across hues. The colors of Virage are independent of this calculation.

- Distinguish the selection accent from both the main button and secondary text. The studio tests keep their distances from the accent at or above 0.09 in OKLab on all seven presets. This is a visual regression threshold for these palettes. Check text contrast separately and retain the selection checkmark. Leave Virage and the single-color fallback independent of the two-color adjustment.
- Check labels against the solid surface and a card tinted with 12% of the label color. Aim for at least 4.5:1 in both modes. Keep secondary text distinct from primary text. Check guidance controls and the progress indicator against their actual backgrounds at 3:1 or better.
- Test long labels out to both edges of every button motif. Limit highlights by day and shadows at night against the actual foreground. Match the SVG matrix in the studio to the Flutter painter. Run `flutter test test/club_palette_test.dart test/club_finish_test.dart test/guide_departure_test.dart` and `node --test test/club_brand.test.cjs` from `packages/app`.
- Use the accent and its foreground for the active tab or chip. Keep a checkmark or a label identifying the selected item. Use the paired action foreground on filled buttons, including Chrome. Motifs inherit the action color at every intensity.
- Use `scheme.scheduled` and `scheme.gallery` for club-aware metadata. Warnings require an icon and a descriptive label. Use patterns for overlapping paths, route alternatives and cycling surfaces.
- Only pass resolved color values to map documents. Include the palette in thumbnail cache keys, clear all variants together and skip interpolated map styles on club changes. Preserve user uploads and the precipitation scale.
- Apply `ClubIllustration` or `ColorScheme.illustrationFilter` to built-in art, including the default helmet and the seasonal fallback for a missing event photo. Apply the filter to the drawing alone so it cannot recolor text or an uploaded photo. Use `ClubAnimation` for motion, with a matching symbol when animations are disabled. Keep the cached file unchanged across accounts.
- Use `Picture` for uploaded web images, `Illustration` for bundled art and map thumbnails, and the same club palette for the replacement when a URL fails. The dark and light versions of server thumbnails use different source colors. Keep the trail and finish distinct when either version is missing. Station icons keep their shapes and a visible name.
- See the [day and night examples](feuille-de-route.md#les-couleurs-du-club-du-départ-au-bilan) and the [studio guide](../packages/frontend/src/guide/web.ts).

## Visual checks

Run `HOLLYBIKE_VISUAL_DIR=/path/to/captures flutter test --no-pub --concurrency=1` from `packages/app` for paired Flutter renders. Check the same web pages in both modes at phone and desktop sizes. In system mode, change the OS preference without reloading. Check a manual override again after a reload.

---

## Reference Implementation

```tsx
import { h } from 'preact';
import {
  Users,
  Calendar,
  LayoutGrid,
  Mail,
  MoreHorizontal,
  ArrowUpRight,
  Plus,
  Search,
  Filter,
  CheckCircle2,
  Clock,
  XCircle,
} from 'lucide-preact';
import { clsx } from 'clsx';

// ============================================================
// CORE DESIGN TOKENS
// ============================================================

// Background: bg-base (main app bg), bg-crust (deepest layer)
// Cards/Surfaces: ui-glass-panel
// Primary action uses --color-copper with --on-action
// Secondary action uses a tinted surface and a teal label
// Text hierarchy: text-text (primary), text-subtext-0 (secondary), text-subtext-1 (tertiary/label)
// Accent colors: text-blue, text-mauve, text-teal, text-pink, text-green, text-yellow, text-red, text-peach
// Shadows: shadow-[0_8px_32px_0_rgba(0,0,0,0.15)] for glass cards

// ============================================================
// GLASS CARD - Core surface component
// ============================================================

const GlassCard = ({ children, className, hover = false }: { children: any, className?: string, hover?: boolean }) => (
  <div className={clsx(
    "relative overflow-hidden",
    "bg-surface-0/30 backdrop-blur-xl",
    "border border-surface-2/30",
    "rounded-3xl shadow-[0_8px_32px_0_rgba(0,0,0,0.15)]",
    hover && "transition-all duration-500 hover:bg-surface-0/50 hover:border-surface-2/50 hover:-translate-y-1 hover:shadow-2xl",
    className
  )}>
    {children}
  </div>
);

// ============================================================
// STAT CARD - Metric display
// ============================================================

const StatCard = ({ title, value, icon: Icon, trend, colorClass }: { title: string, value: string, icon: any, trend: string, colorClass: string }) => (
  <GlassCard className="p-6" hover>
    <div className="flex justify-between items-start mb-4">
      <div className={clsx("p-3 rounded-2xl bg-surface-1/40 border border-surface-2/30", colorClass)}>
        <Icon size={22} />
      </div>
      <div className="flex items-center gap-1 text-[10px] font-bold px-2 py-1 rounded-full bg-surface-1/50 border border-surface-2/20 text-subtext-0">
        <ArrowUpRight size={12} className="text-green" />
        {trend}
      </div>
    </div>
    <div>
      <p className="text-subtext-1 text-sm font-medium mb-1 uppercase tracking-wider">{title}</p>
      <h3 className="text-3xl font-bold tracking-tight text-text">{value}</h3>
    </div>
  </GlassCard>
);

// ============================================================
// STATUS BADGES
// ============================================================

const StatusBadge = ({ status }: { status: 'Complété' | 'En attente' | 'Annulé' | 'Actif' }) => {
  const styles: Record<string, string> = {
    'Complété': 'bg-surface-0/40 text-subtext-1 border-surface-2/20',
    'Actif': 'bg-teal/10 text-teal border-teal/20',
    'En attente': 'bg-yellow/10 text-yellow border-yellow/20',
    'Annulé': 'bg-red/10 text-red border-red/20',
  };
  const Icons: Record<string, any> = { 'Complété': CheckCircle2, 'Actif': CheckCircle2, 'En attente': Clock, 'Annulé': XCircle };
  const Icon = Icons[status];
  return (
    <span className={clsx("inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-semibold border backdrop-blur-md", styles[status])}>
      {Icon && <Icon size={14} />}
      {status}
    </span>
  );
};

// ============================================================
// BUTTONS
// ============================================================

// Use the shared Button component. Loading disables activation.
<Button loading={saving}>Enregistrer</Button>
<Button tone={"secondary"}>Actualiser</Button>
<ButtonDanger>Supprimer</ButtonDanger>

// Pagination Button (active)
// className="px-4 py-1.5 rounded-lg bg-surface-2/40 border border-surface-2/60 text-text hover:bg-surface-2/60 transition-colors"

// Pagination Button (disabled)
// className="px-4 py-1.5 rounded-lg border border-surface-2/30 text-subtext-0 hover:bg-surface-1/50 transition-colors disabled:opacity-50"

// ============================================================
// INPUTS
// ============================================================

// Search Input with icon
// Container: "relative group"
// Icon: "absolute left-3 top-1/2 -translate-y-1/2 text-subtext-1 transition-colors group-focus-within:text-blue"
// Input: "bg-surface-1/30 border border-surface-2/30 rounded-xl py-2 pl-10 pr-4 text-sm focus:outline-none focus:ring-2 focus:ring-blue/30 focus:border-blue/50 transition-all w-64"

// Standard Input
// "bg-surface-1/30 border border-surface-2/30 rounded-xl py-2.5 px-4 text-sm focus:outline-none focus:ring-2 focus:ring-blue/30 focus:border-blue/50 transition-all w-full"

// ============================================================
// TABLE STYLES
// ============================================================

// Table container: inside a GlassCard with p-1
// Table header row: "text-subtext-1 text-xs uppercase tracking-widest border-b border-surface-1/20"
// Table header cell: "px-6 py-5 font-semibold"
// Table body row: "group transition-colors hover:bg-white/5" with "divide-y divide-surface-1/10" on tbody
// Table body cell: "px-6 py-5"
// Avatar in table: "w-10 h-10 rounded-xl bg-gradient-to-br from-blue/20 to-mauve/20 border border-surface-2/30 flex items-center justify-center text-blue font-bold"
// Table footer: "p-4 bg-surface-0/20 flex items-center justify-between text-sm border-t border-surface-1/30"

// ============================================================
// SIDEBAR
// ============================================================

// Sidebar bg: GlassCard style with "bg-surface-0/30 backdrop-blur-xl border-r border-surface-2/30"
// Nav item: "flex items-center gap-3 px-4 py-2.5 rounded-xl text-subtext-0 hover:bg-surface-0/40 hover:text-text transition-all"
// Active nav item: "bg-surface-0/50 text-text border border-surface-2/20"
// Section label: "text-[10px] font-bold uppercase tracking-[0.2em] text-subtext-1 px-4 mb-2 mt-4"

// ============================================================
// HEADER
// ============================================================

// Header: "relative z-10 mb-10 flex flex-col md:flex-row md:items-end justify-between gap-6"
// Page title: "text-4xl font-bold tracking-tight mb-2"
// Subtitle: "text-subtext-0 max-w-lg"
// Vibe label/badge: "inline-block px-3 py-1 rounded-lg bg-mauve/10 border border-mauve/20 text-mauve text-[10px] font-bold uppercase tracking-[0.2em] mb-4"

// ============================================================
// MODAL
// ============================================================

// Modal opens a native dialog. Give every dialog a title and check
// that Escape returns focus to the control that opened it.
<Modal title={"Inviter des membres"} visible={open} setVisible={setOpen}>
  {content}
</Modal>

// ============================================================
// BACKGROUND BLOBS (ambient depth)
// ============================================================

// Place these inside the main layout, behind content with pointer-events-none
// <div className="absolute top-[-10%] left-[-10%] w-[40%] h-[40%] bg-mauve/10 blur-[120px] rounded-full pointer-events-none" />
// <div className="absolute bottom-[0%] right-[-5%] w-[35%] h-[35%] bg-blue/10 blur-[120px] rounded-full pointer-events-none" />
// <div className="absolute top-[20%] right-[10%] w-[25%] h-[25%] bg-pink/5 blur-[100px] rounded-full pointer-events-none" />

// ============================================================
// DROPDOWN
// ============================================================

// Dropdown container: GlassCard style, "bg-surface-0/60 backdrop-blur-xl border border-surface-2/30 rounded-2xl shadow-[0_8px_32px_0_rgba(0,0,0,0.2)] overflow-hidden"
// Dropdown item: "px-4 py-2.5 hover:bg-surface-0/40 transition-colors flex items-center gap-2 text-sm"
// Dropdown trigger: "flex items-center gap-2 px-4 py-2 rounded-xl bg-surface-0/40 border border-surface-2/30 hover:bg-surface-0/60 transition-all"

// ============================================================
// SELECT
// ============================================================

// Use the shared Select with a native picker and a descriptive label.
<Select label={"Association"} options={options} value={id} onChange={setId} searchable />

// ============================================================
// CHECKBOX
// ============================================================

// Use a labelled native checkbox with a 44 px hit target.
<CheckBox label={user.username} checked={selected} toggle={toggle}/>

// ============================================================
// CALENDAR
// ============================================================

// Calendar container: GlassCard style
// Day cell: "w-10 h-10 rounded-xl flex items-center justify-center text-sm hover:bg-surface-0/40 transition-colors cursor-pointer"
// Selected day: "bg-blue text-crust rounded-xl"
// Today: "border border-blue/30"

// ============================================================
// FORM LAYOUT
// ============================================================

// Form field label: "text-sm font-medium text-subtext-1 mb-1.5"
// Form group: "flex flex-col gap-1.5"
// Form section: "flex flex-col gap-6"

// ============================================================
// LOGIN PAGE
// ============================================================

// Full-screen centered over the contour pattern
// Login card: GlassCard with generous padding "p-10"
// Place Brand above the card and ThemePicker below it

// ============================================================
// SCROLLBAR (already handled in main CSS)
// ============================================================
// scrollbar-width: thin
// scrollbar-color uses overlay-0

// ============================================================
// TRANSITIONS & ANIMATIONS
// ============================================================

// Default transition: "transition-all duration-200" or "transition-colors"
// Hover lift: "hover:-translate-y-1 hover:shadow-2xl"
// Active press: "active:scale-95"
// Glass cards: "transition-all duration-500"
// Focus ring: "focus:ring-2 focus:ring-blue/30 focus:border-blue/50"

// ============================================================
// TYPOGRAPHY
// ============================================================

// Font: Inter, sans-serif (already set globally)
// Weight: 600 default (semi-bold)
// Page title: text-4xl font-bold tracking-tight
// Section title: text-xl font-bold
// Card title: text-3xl font-bold tracking-tight
// Body: text-sm
// Label: text-xs uppercase tracking-widest or tracking-[0.2em]
// Tiny: text-[10px] font-bold

// ============================================================
// SPACING
// ============================================================

// Page padding: p-4 md:p-8
// Card padding: p-6
// Modal padding: p-8
// Gap between cards: gap-6
// Gap inside forms: gap-6
// Gap between sections: mb-10
```
