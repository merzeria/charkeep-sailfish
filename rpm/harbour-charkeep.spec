# Pure QML + Python: no compiling, one noarch package for every Sailfish
# phone. Built by bin/build-rpm, in any container with rpmbuild.
Name:       harbour-charkeep
Summary:    D&D 5e characters at the table
Version:    %{?version}%{!?version:0.1.0}
Release:    1
License:    MIT
BuildArch:  noarch
URL:        https://github.com/merzeria/charkeep-sailfish
Source0:    %{name}-%{version}.tar.gz
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   pyotherside-qml-plugin-python3-qt5 >= 1.5.1
Requires:   libsailfishapp-launcher
# Nemo.KeepAlive, for keeping the screen on (Options).
Requires:   libkeepalive
AutoReqProv: no

# Sailfish's rpm reads gzip payloads everywhere; leave out the build host's
# own steps (bytecode for its Python, stripping, debug info).
%define _rpmformat 4
%define _binary_payload w9.gzdio
%define _source_payload w9.gzdio
%global __os_install_post %{nil}
%global __brp_python_bytecompile %{nil}
%global debug_package %{nil}

%description
Character Keeper for Sailfish OS: a D&D 5e character's hit points, rolls
for every number on the sheet, attacks, resources and rests, and a dice
tray. Characters sync with Character Keeper on the computer, or come as
shared .charkeep files.

%prep
%setup -q

%build

%install
mkdir -p %{buildroot}%{_datadir}/%{name}
cp -r qml python %{buildroot}%{_datadir}/%{name}/
install -D -m 644 %{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
for s in 86 108 128 172; do
  install -D -m 644 icons/${s}x${s}.png %{buildroot}%{_datadir}/icons/hicolor/${s}x${s}/apps/%{name}.png
done

%files
%defattr(-,root,root,-)
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png
