%% Current Transfer Length for Single HTS Tape
% Based on: Stenvall et al., "Current transfer length revisited"

%clear; 
%clc; 
close all;

%% ---------------- INPUT PARAMETERS ----------------
I0 = 100;                 % Total injected current [A]

w  = 4e-3;                % Tape width [m]
hm = 20e-6;               % Copper/stabilizer thickness [m]
hsc = 1e-6;               % Superconducting layer thickness [m]

rho_m  = 2.0e-10;         % Copper resistivity at operating temp [Ohm.m]
rho_sc = 1e-16;               % HTS resistivity [Ohm.m], use 0 for ideal SC

%Rb = 25e-12;              % Interface/contact resistance [Ohm.m^2]
                           % 25 micro-ohm.mm^2 = 25e-12 Ohm.m^2

%% Rb
%Rb = 2.5e-10;   % Ohm.m^2 (250 μΩ·mm²)
%Rb  = 2.5e-11;   % Ohm.m^2 (25 μΩ·mm²)
Rb = 2.5e-12;   % Ohm.m^2 (2.5 μΩ·mm²)
%%

ICTL = 0.99;              % Criterion: 99% current transferred to HTS
ECTL = 1e-4;              % Electric field criterion [V/m]
                           % 1 uV/cm = 1e-4 V/m

%% ---------------- ANALYTICAL CTL MODEL ----------------
alpha = rho_m / (Rb * hm);

if rho_sc == 0
    % Ideal superconducting layer
    CTL_I = -(1 / sqrt(alpha)) * log(1 - ICTL);

    CTL_E = -(1 / sqrt(alpha)) * log((ECTL * w) / (alpha * Rb * I0));

else
    beta  = rho_sc / (Rb * hsc);
    gamma = alpha + beta;
    delta = alpha * I0;

    CTL_I = -(1 / sqrt(gamma)) * log(1 - (gamma / alpha) * ICTL);

    CTL_E = -(1 / sqrt(gamma)) * ...
        log(1 - gamma/alpha + (ECTL * w * hm * gamma) / (rho_m * delta));
end

%% ---------------- DISPLAY RESULTS ----------------
fprintf('--- Current Transfer Length Result ---\n');
fprintf('I0      = %.2f A\n', I0);
fprintf('w       = %.3f mm\n', w*1e3);
fprintf('hm      = %.3f um\n', hm*1e6);
fprintf('hsc     = %.3f um\n', hsc*1e6);
fprintf('rho_m   = %.3e Ohm.m\n', rho_m);
fprintf('Rb      = %.3e Ohm.m^2\n', Rb);
fprintf('\n');

fprintf('CTL based on %.2f%% current transfer = %.3f mm\n', ...
    ICTL*100, CTL_I*1e3);

fprintf('CTL based on E = %.2e V/m = %.3f mm\n', ...
    ECTL, CTL_E*1e3);

%% ---------------- CURRENT DISTRIBUTION ALONG TAPE ----------------
x = linspace(0, 5*CTL_I, 1000);

if rho_sc == 0
    Isc = I0 * (1 - exp(-sqrt(alpha)*x));
    Im  = I0 * exp(-sqrt(alpha)*x);
else
    beta  = rho_sc / (Rb * hsc);
    gamma = alpha + beta;
    delta = alpha * I0;

    Isc = (delta/gamma) * (1 - exp(-sqrt(gamma)*x));
    Im  = I0 - Isc;
end

%% ---------------- PLOT ----------------
figure;
plot(x*1e3, Isc, 'LineWidth', 2); hold on;
plot(x*1e3, Im, '--', 'LineWidth', 2);
xline(CTL_I*1e3, ':', 'CTL', 'LineWidth', 1.5);

xlabel('Distance from current contact [mm]');
ylabel('Current [A]');
legend('Current in HTS layer', 'Current in copper/stabilizer', 'Location', 'best');
grid on;
title('Current Transfer into Single HTS Tape');