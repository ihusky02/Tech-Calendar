Name:       harbour-tech-calendar
Provides:   tech.calendar.com.pl
Summary:    Native modern Sailfish OS calendar application
Version:    0.1.2
Release:    1
License:    GPL-3.0-or-later
URL:        https://github.com/ihusky02/Tech-Calendar
Source0:    %{name}-%{version}.tar.gz
BuildArch:  noarch

Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   libsailfishapp-launcher
Requires:   pyotherside-qml-plugin-python3-qt5 >= 1.5
Requires:   nemo-qml-plugin-calendar-qt5
Requires:   nemo-qml-plugin-dbus-qt5

%description
Tech-Calendar is a native, modern Sailfish OS calendar application built on
Sailfish Silica and org.nemomobile.calendar (mKCal), offering Agenda, Month,
3-Day/Week, and Day views with two-way synchronization for existing Sailfish OS
Google Calendar and CalDAV accounts plus native reminders.

%prep
%setup -q -n %{name}-%{version}

%build
# Pure QML + Python 3 (no compilation needed)

%install
rm -rf %{buildroot}
mkdir -p %{buildroot}%{_datadir}/%{name}/qml/pages
mkdir -p %{buildroot}%{_datadir}/%{name}/qml/components
mkdir -p %{buildroot}%{_datadir}/%{name}/qml/cover
mkdir -p %{buildroot}%{_datadir}/%{name}/python
mkdir -p %{buildroot}%{_datadir}/applications
mkdir -p %{buildroot}%{_datadir}/dbus-1/services
mkdir -p %{buildroot}%{_sysconfdir}/sailjail/permissions

cp -a qml/* %{buildroot}%{_datadir}/%{name}/qml/
cp -a python/* %{buildroot}%{_datadir}/%{name}/python/
cp -a techapps-settings %{buildroot}%{_datadir}/%{name}/techapps-settings
cp -a VERSION %{buildroot}%{_datadir}/%{name}/VERSION
install -m 0644 %{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
install -m 0644 sailjail/TechSuite.permission %{buildroot}%{_sysconfdir}/sailjail/permissions/TechSuite.permission
install -m 0644 dbus/org.techsuite.Calendar.service %{buildroot}%{_datadir}/dbus-1/services/org.techsuite.Calendar.service

for sz in 86 108 128 172; do
    mkdir -p %{buildroot}%{_datadir}/icons/hicolor/${sz}x${sz}/apps
    install -m 0644 icons/%{name}-${sz}.png %{buildroot}%{_datadir}/icons/hicolor/${sz}x${sz}/apps/%{name}.png
done

%files
%defattr(-,root,root,-)
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/dbus-1/services/org.techsuite.Calendar.service
%{_sysconfdir}/sailjail/permissions/TechSuite.permission
%{_datadir}/icons/hicolor/*/apps/%{name}.png

%post
if [ -f %{_datadir}/%{name}/techapps-settings/install-techapps-hub.sh ]; then
    sh %{_datadir}/%{name}/techapps-settings/install-techapps-hub.sh %{_datadir}/%{name}/techapps-settings || true
fi
