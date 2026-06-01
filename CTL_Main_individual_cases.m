%% CTL_Main.m
% Current Transfer Length (CTL) calculator for individual REBCO tape
% Cases from Pi et al.: front, reverse, and lateral/edge contact.
% Stack model is intentionally skipped in this version.
%
% Sequence:
%   1) Define paper baseline material/tape values.
%   2) Define user material/tape values.
%   3) Back-calculate effective Rb from paper CTL values.
%   4) Apply same effective Rb values to user tape.
%   5) Plot current transfer curves.
%
% Paper uses Icriterion = 0.95:
%   CTL = distance where I_REBCO/I0 = 95%.
%
% Pi et al. report:
%   Front contact   CTL95 = 3.6 mm
%   Reverse contact CTL95 = 4.3 mm
%   Edge contact    CTL95 = 6.0 mm

clear; clc; close all;

%% 1. Controls
criterion = 0.95;      % 95% current transfer
I0        = 75;        % current for plotting [A]
useFiniteREBCOResistivity = false;

%% 2. Paper baseline values
paperMat  = definePaperMaterials();
paperTape = definePaperTape();
paperCase = definePaperCases();

fprintf('\n============================================================\n');
fprintf('PAPER BASELINE INPUTS USED FOR Rb CALIBRATION\n');
fprintf('============================================================\n');
printMaterialAndTape('Paper baseline', paperMat, paperTape);

%% 3. User tape values
% For now these are the same as the paper values.
% Later update defineUserMaterials() and defineUserTape().
userMat  = defineUserMaterials();
userTape = defineUserTape();

fprintf('\n============================================================\n');
fprintf('USER TAPE INPUTS USED FOR CTL PREDICTION\n');
fprintf('============================================================\n');
printMaterialAndTape('User tape', userMat, userTape);

%% 4. Calibrate effective Rb from paper CTL values
calibratedCases = calibrateRbFromPaperCases( ...
    paperCase, paperMat, paperTape, criterion, useFiniteREBCOResistivity);

fprintf('\n============================================================\n');
fprintf('EFFECTIVE Rb CALIBRATED FROM PAPER CTL VALUES\n');
fprintf('============================================================\n');
printCaseTable(calibratedCases);

%% 5. Apply calibrated Rb values to user tape
userCases = calculateUserCTLFromCalibratedRb( ...
    calibratedCases, userMat, userTape, criterion, useFiniteREBCOResistivity);

fprintf('\n============================================================\n');
fprintf('PREDICTED CTL FOR USER TAPE USING PAPER-CALIBRATED Rb\n');
fprintf('============================================================\n');
printCaseTable(userCases);

%% 6. Pure material Rb checks
fprintf('\n============================================================\n');
fprintf('PURE MATERIAL AREA RESISTANCE CHECKS\n');
fprintf('============================================================\n');

Rb_Ag_user = areaResistance(userMat.rhoAg, userTape.hAg);
fprintf('User Ag layer Rb = rhoAg*hAg = %.3e Ohm.m^2 = %.4f microOhm.mm^2\n', ...
    Rb_Ag_user, ohmM2_to_microOhmMm2(Rb_Ag_user));

if isfield(userMat, 'rhoSolder') && isfield(userTape, 'hSolder')
    Rb_solder_user = areaResistance(userMat.rhoSolder, userTape.hSolder);
    fprintf('User solder layer Rb = rhoSolder*hSolder = %.3e Ohm.m^2 = %.4f microOhm.mm^2\n', ...
        Rb_solder_user, ohmM2_to_microOhmMm2(Rb_solder_user));
end

fprintf('\nImportant: pure Ag/solder Rb is usually much smaller than calibrated edge Rb.\n');
fprintf('The calibrated Rb includes geometry/contact-path effects from the paper cases.\n');

%% 7. Plot current transfer
x = linspace(0, 20e-3, 1000);

plotCurrentTransferCases(x, I0, paperMat, paperTape, calibratedCases, ...
    criterion, 'Paper baseline: current transfer using calibrated Rb');

plotCurrentTransferCases(x, I0, userMat, userTape, userCases, ...
    criterion, 'User tape: current transfer using same calibrated Rb');

%% ========================================================================
% Local functions
% ========================================================================

function mat = definePaperMaterials()
    mat.rhoCu    = microOhmCm_to_ohmM(0.19);
    mat.rhoAg    = microOhmCm_to_ohmM(0.27);
    mat.rhoSub   = microOhmCm_to_ohmM(125);
    mat.rhoREBCO = 0;
    mat.rhoSolder = 1.5e-7;  % placeholder for later user comparison
end

function tape = definePaperTape()
    tape.w      = 2e-3;
    tape.hTotal = 90e-6;
    tape.hCu    = 18e-6;
    tape.hAg    = 3e-6;
    tape.hREBCO = 1e-6;
    tape.hSub   = 50e-6;
    tape.Ic     = 75;
    tape.hSolder = 10e-6;     % placeholder for later user comparison
end

function cases = definePaperCases()
    cases(1).name      = 'Front contact';
    cases(1).shortName = 'Front';
    cases(1).CTL_paper = 3.6e-3;
    cases(1).note      = 'Copper current injector on REBCO/front side';

    cases(2).name      = 'Reverse contact';
    cases(2).shortName = 'Reverse';
    cases(2).CTL_paper = 4.3e-3;
    cases(2).note      = 'Copper current injector on substrate/rear side';

    cases(3).name      = 'Edge/lateral contact';
    cases(3).shortName = 'Edge';
    cases(3).CTL_paper = 6.0e-3;
    cases(3).note      = 'Copper current injector on lateral edge of tape';
end

function mat = defineUserMaterials()
    % For comparison, initially same as paper.
    mat = definePaperMaterials();

    % Later update here, for example:
    % mat.rhoCu = microOhmCm_to_ohmM(0.25);
    % mat.rhoAg = microOhmCm_to_ohmM(0.30);
    % mat.rhoSub = microOhmCm_to_ohmM(130);
    % mat.rhoSolder = 1.5e-7;
end

function tape = defineUserTape()
    % For comparison, initially same as paper.
    tape = definePaperTape();

    % Later update here, for example:
    % tape.w      = 4e-3;
    % tape.hTotal = 54e-6;
    % tape.hCu    = 20e-6;
    % tape.hAg    = 2e-6;
    % tape.hREBCO = 1e-6;
    % tape.hSub   = 30e-6;
    % tape.Ic     = 130;
    % tape.hSolder = 10e-6;
end

function casesOut = calibrateRbFromPaperCases(casesIn, mat, tape, criterion, useFiniteREBCO)
    casesOut = casesIn;

    for k = 1:numel(casesIn)
        CTL_known = casesIn(k).CTL_paper;

        if useFiniteREBCO
            rhoSC = mat.rhoREBCO;
        else
            rhoSC = 0;
        end

        Rb_eff = rbFromKnownCTL( ...
            mat.rhoCu, tape.hCu, CTL_known, criterion, rhoSC, tape.hREBCO);

        alpha = alphaParameter(mat.rhoCu, tape.hCu, Rb_eff);
        beta  = betaParameter(rhoSC, tape.hREBCO, Rb_eff);
        gamma = alpha + beta;

        casesOut(k).Rb_eff = Rb_eff;
        casesOut(k).alpha  = alpha;
        casesOut(k).beta   = beta;
        casesOut(k).gamma  = gamma;
        casesOut(k).CTL    = CTL_known;
    end
end

function casesOut = calculateUserCTLFromCalibratedRb(casesIn, mat, tape, criterion, useFiniteREBCO)
    casesOut = casesIn;

    for k = 1:numel(casesIn)
        Rb_eff = casesIn(k).Rb_eff;

        if useFiniteREBCO
            rhoSC = mat.rhoREBCO;
        else
            rhoSC = 0;
        end

        CTL = ctlCurrentBased( ...
            mat.rhoCu, tape.hCu, Rb_eff, criterion, rhoSC, tape.hREBCO);

        alpha = alphaParameter(mat.rhoCu, tape.hCu, Rb_eff);
        beta  = betaParameter(rhoSC, tape.hREBCO, Rb_eff);
        gamma = alpha + beta;

        casesOut(k).CTL   = CTL;
        casesOut(k).alpha = alpha;
        casesOut(k).beta  = beta;
        casesOut(k).gamma = gamma;
    end
end

function CTL = ctlCurrentBased(rhoMatrix, hMatrix, Rb, criterion, rhoSC, hSC)
    if nargin < 5
        rhoSC = 0;
        hSC = 1e-6;
    end

    alpha = alphaParameter(rhoMatrix, hMatrix, Rb);
    beta  = betaParameter(rhoSC, hSC, Rb);
    gamma = alpha + beta;

    arg = 1 - (gamma / alpha) * criterion;

    if arg <= 0
        CTL = inf;
    else
        CTL = -(1 / sqrt(gamma)) * log(arg);
    end
end

function Rb = rbFromKnownCTL(rhoMatrix, hMatrix, CTL, criterion, rhoSC, hSC)
    if nargin < 5
        rhoSC = 0;
        hSC = 1e-6;
    end

    if rhoSC == 0
        alpha = (-log(1 - criterion) / CTL)^2;
        Rb = rhoMatrix / (alpha * hMatrix);
        return;
    end

    objective = @(logRb) ctlCurrentBased( ...
        rhoMatrix, hMatrix, exp(logRb), criterion, rhoSC, hSC) - CTL;

    logRbGuess = log(rhoMatrix * CTL^2 / hMatrix);
    Rb = exp(fzero(objective, logRbGuess));
end

function Isc = currentInSuperconductor(x, I0, rhoMatrix, hMatrix, Rb, rhoSC, hSC)
    alpha = alphaParameter(rhoMatrix, hMatrix, Rb);
    beta  = betaParameter(rhoSC, hSC, Rb);
    gamma = alpha + beta;
    delta = alpha * I0;

    Isc = (delta / gamma) .* (1 - exp(-sqrt(gamma) .* x));
end

function alpha = alphaParameter(rhoMatrix, hMatrix, Rb)
    alpha = rhoMatrix / (Rb * hMatrix);
end

function beta = betaParameter(rhoSC, hSC, Rb)
    beta = rhoSC / (Rb * hSC);
end

function Rb = areaResistance(rho, thickness)
    Rb = rho * thickness;
end

function rho = microOhmCm_to_ohmM(value_microOhm_cm)
    rho = value_microOhm_cm * 1e-8;
end

function value = ohmM2_to_microOhmMm2(Rb_ohm_m2)
    value = Rb_ohm_m2 / 1e-12;
end

function printMaterialAndTape(label, mat, tape)
    fprintf('%s:\n', label);
    fprintf('  w        = %.3f mm\n', tape.w*1e3);
    fprintf('  hTotal   = %.3f um\n', tape.hTotal*1e6);
    fprintf('  hCu      = %.3f um\n', tape.hCu*1e6);
    fprintf('  hAg      = %.3f um\n', tape.hAg*1e6);
    fprintf('  hREBCO   = %.3f um\n', tape.hREBCO*1e6);
    fprintf('  hSub     = %.3f um\n', tape.hSub*1e6);
    fprintf('  Ic       = %.3f A\n', tape.Ic);
    fprintf('  rhoCu    = %.3e Ohm.m\n', mat.rhoCu);
    fprintf('  rhoAg    = %.3e Ohm.m\n', mat.rhoAg);
    fprintf('  rhoSub   = %.3e Ohm.m\n', mat.rhoSub);
    fprintf('  rhoREBCO = %.3e Ohm.m\n', mat.rhoREBCO);
end

function printCaseTable(cases)
    fprintf('%-24s %-12s %-14s %-14s %-14s %-14s\n', ...
        'Case', 'CTL [mm]', 'Rb [uOhm mm2]', 'alpha [1/m2]', 'beta [1/m2]', 'gamma [1/m2]');
    fprintf('%s\n', repmat('-', 1, 98));

    for k = 1:numel(cases)
        fprintf('%-24s %-12.4f %-14.4f %-14.4e %-14.4e %-14.4e\n', ...
            cases(k).name, ...
            cases(k).CTL*1e3, ...
            ohmM2_to_microOhmMm2(cases(k).Rb_eff), ...
            cases(k).alpha, ...
            cases(k).beta, ...
            cases(k).gamma);
    end
end

function plotCurrentTransferCases(x, I0, mat, tape, cases, criterion, plotTitle)
    figure;
    hold on; grid on; box on;

    for k = 1:numel(cases)
        Rb = cases(k).Rb_eff;

        Isc = currentInSuperconductor( ...
            x, I0, mat.rhoCu, tape.hCu, Rb, mat.rhoREBCO, tape.hREBCO);

        plot(x*1e3, Isc/I0, 'LineWidth', 2, ...
            'DisplayName', sprintf('%s: CTL %.2f mm', ...
            cases(k).shortName, cases(k).CTL*1e3));
    end

    yline(criterion, '--', sprintf('%.0f%% criterion', criterion*100), ...
        'LineWidth', 1.5);

    xlabel('Length from current contact, x [mm]');
    ylabel('I_{REBCO}(x) / I_0');
    title(plotTitle);
    legend('Location', 'southeast');
end
