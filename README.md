<p align="center">
  <img src="icons/harbour-tech-calendar-512.png" alt="Tech-Calendar Icon" width="128" />
</p>

<h1 align="center">Tech-Calendar</h1>

<p align="center">
  A clean, native calendar app for Sailfish OS — built with Silica and mKCal.
</p>

---

**Tech-Calendar** (`harbour-tech-calendar`) is a native Sailfish OS calendar built for everyday speed and readability. It plugs straight into Sailfish OS's built-in calendar storage (`org.nemomobile.calendar` / `mKCal`), so your existing local calendars, Google Calendar, and CalDAV accounts work out of the box with two-way sync and native reminders.

### What's inside
- **Flexible views:** Switch easily between Agenda, Month, 3-Day, Week, and Day views.
- **Native Sailfish sync:** Works with the Google Calendar and CalDAV accounts already configured in Sailfish OS.
- **Lightweight by design:** Pure QML/Silica UI with a tiny on-demand Python helper — no heavy background services.
- **Unified Sailfish OS Settings (`Settings → System → TechApps`):** Integrates directly into Sailfish OS System Settings via the shared pluggable **TechApps** hub.

### Unified Sailfish OS Settings (`Settings → System → TechApps`)

Instead of adding separate settings entries for every app, all applications in the Tech suite share one native **Settings → System → TechApps** hub with a custom Ambience-adaptive Silica microchip icon.

- **Installed automatically with any Tech app:** Regardless of which Tech suite app a user installs first (**Tech-Calendar**, **Tech-Web**, **Tech-Music**, or future apps), the shared **TechApps** hub is deployed automatically into Sailfish OS (with version-safe protection so an older package never downgrades a newer hub).
- **Drop-in plug-in architecture:** Each Tech app registers its own manifest and dedicated settings page in `/usr/share/techapps-settings/apps.d/`. As additional Tech apps are installed, they automatically plug into the same **TechApps** hub with their own dedicated tab — for Tech-Calendar, giving quick access to default view, first day of week, 24-hour clock, week numbers, default reminders, and Stable/Alpha update channel.

### Release channels
- **Stable (`Tech-Calendar`)** — Only tested, verified releases land here.
- **Alpha (`Tech-Calendar-alpha`)** — Early test builds and experimental changes live at [ihusky02/Tech-Calendar-alpha](https://github.com/ihusky02/Tech-Calendar-alpha).

## Built with AI & Vibe Coding

Tech-Calendar is built collaboratively through human-guided vibe coding with **Antigravity (Google DeepMind)**.

## License

Licensed under **GPL-3.0-or-later** — see [`LICENSE`](LICENSE).
