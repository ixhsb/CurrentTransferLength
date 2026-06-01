%% CTL_Main.m
% Modular current transfer length calculator for REBCO tape / HTS stack
% Author: M. H. Iftikhar workflow
%% CTL_Main.m
% Edge current transfer from copper cap into HTS tape stack
% Model:
% Copper cap carries total current along x
% Each tape edge is connected to copper cap through solder/contact resistance
% All tapes are fed in parallel from the copper cap

clear; clc; close all;

%% Inputs
mat       = defineMaterials();
tape      = defineTape();
solder    = defineSolder();
cap       = defineCopperCap();
stack     = defineStack();

criterion = 0.95;

%% Single-tape reference from paper lateral/edge contact
paper.edgeCTL = 6e-3;   % 6 mm at 95% transfer

Rb_edge_eff = rbFromKnownCTL( ...
    mat.rhoCu, tape.hCu, paper.edgeCTL, criterion);

fprintf('\n--- Calibrated single-tape edge contact ---\n');
printCTLResult('Single tape edge contact', Rb_edge_eff, paper.edgeCTL);

%% Run copper-cap to parallel tape-edge stack model
result = solveParallelEdgeStack(cap, stack, tape, mat, solder, Rb_edge_eff, criterion);

fprintf('\n--- Parallel Edge Stack Result ---\n');
fprintf('Number of tapes              = %d\n', stack.Ntapes);
fprintf('Total current                = %.2f A\n', stack.I0);
fprintf('Model length                 = %.2f mm\n', stack.length*1e3);
fprintf('dx                           = %.3f mm\n', stack.dx*1e3);
fprintf('Copper cap R per segment     = %.3e Ohm\n', result.Rcap);
fprintf('Tape R per segment           = %.3e Ohm\n', result.Rtape);
fprintf('Interface R per tape segment = %.3e Ohm\n', result.Rinterface);
fprintf('Stack CTL %.0f%%              = %.3f mm\n', criterion*100, result.CTL*1e3);

%% Plots
plotStackTransfer(result, criterion);
plotTapeCurrents(result);
plotCapCurrent(result);

%% ================================================================
% Local functions
% ================================================================

function mat = defineMaterials()
    mat.rhoCu    = 0.19e-8;     % copper resistivity [Ohm.m] at 77 K
    mat.rhoAg    = 0.27e-8;     % silver resistivity [Ohm.m] at 77 K
    mat.rhoSub   = 125e-8;      % substrate resistivity [Ohm.m]
    mat.rhoREBCO = 0;           % below Ic approximation
end
%Alpha=mat.rhoCu/(Rb*tape.hCu)

function tape = defineTape()
    tape.w      = 2e-3;         % tape width [m]
    tape.hTotal = 90e-6;        % total tape thickness [m]
    tape.hCu    = 18e-6;        % copper thickness [m]
    tape.hAg    = 3e-6;         % silver thickness [m]
    tape.hREBCO = 1e-6;         % REBCO layer thickness [m]
    tape.hSub   = 50e-6;        % substrate thickness [m]
    tape.Ic     = 75;           % Ic per tape [A]
end


function solder = defineSolder()
    solder.rho = 1.5e-7;        % solder resistivity [Ohm.m], update this
    solder.t   = 10e-6;         % solder thickness between cap and tape edge [m]
end


function cap = defineCopperCap()
    cap.rho = 0.19e-8;          % copper cap resistivity [Ohm.m]
    cap.width = 10e-3;          % copper cap width [m], update this
    cap.thickness = 5e-3;       % copper cap thickness [m], update this
end


function stack = defineStack()
    stack.Ntapes = 100;         % number of parallel tapes
    stack.I0     = 4000;        % total current in copper cap [A]
    stack.length = 150e-3;      % model length [m]
    stack.dx     = 0.25e-3;     % segment length [m]
end


function result = solveParallelEdgeStack(cap, stack, tape, mat, solder, Rb_edge_eff, criterion)

    Nt = stack.Ntapes;
    dx = stack.dx;
    x  = 0:dx:stack.length;
    Nx = numel(x);

    % Nodes:
    % 1 copper cap node per x station
    % Nt tape nodes per x station
    Nnodes = (Nt + 1) * Nx;

    capNode  = @(j) (j-1)*(Nt+1) + 1;
    tapeNode = @(i,j) (j-1)*(Nt+1) + 1 + i;

    G = sparse(Nnodes, Nnodes);
    I = zeros(Nnodes, 1);

    %% Resistances

    % Copper cap longitudinal resistance
    Acap = cap.width * cap.thickness;
    Rcap = cap.rho * dx / Acap;

    % Tape longitudinal resistance, using copper stabiliser path
    AtapeCu = tape.w * tape.hCu;
    Rtape = mat.rhoCu * dx / AtapeCu;

    % Interface/contact resistance from copper cap to each tape edge
    % Contact area per tape segment for edge contact:
    % area = tape thickness exposed at edge * segment length
    Aedge = tape.hTotal * dx;

    % Physical solder-only area resistance
    Rb_solder = solder.rho * solder.t;

    % Use the larger/more conservative of:
    % 1) solder-only resistance
    % 2) effective edge resistance calibrated from paper
    Rb_used = max(Rb_solder, Rb_edge_eff);

    Rinterface = Rb_used / Aedge;

    %% Build cap longitudinal connections
    for j = 1:Nx-1
        G = addResistor(G, capNode(j), capNode(j+1), Rcap);
    end

    %% Build each tape longitudinal connections
    for i = 1:Nt
        for j = 1:Nx-1
            G = addResistor(G, tapeNode(i,j), tapeNode(i,j+1), Rtape);
        end
    end

    %% Build cap-to-each-tape edge interface at each x station
    for j = 1:Nx
        for i = 1:Nt
            G = addResistor(G, capNode(j), tapeNode(i,j), Rinterface);
        end
    end

    %% Current source: inject into copper cap at x = 0
    I(capNode(1)) = stack.I0;

    %% Current sink: remove current from all tape ends equally
    for i = 1:Nt
        I(tapeNode(i,Nx)) = I(tapeNode(i,Nx)) - stack.I0/Nt;
    end

    %% Ground one node
    groundNode = tapeNode(Nt,Nx);
    G(groundNode,:) = 0;
    G(:,groundNode) = 0;
    G(groundNode,groundNode) = 1;
    I(groundNode) = 0;

    %% Solve voltage
    V = G \ I;

    %% Extract voltages
    Vcap = zeros(1, Nx);
    Vtape = zeros(Nt, Nx);

    for j = 1:Nx
        Vcap(j) = V(capNode(j));
        for i = 1:Nt
            Vtape(i,j) = V(tapeNode(i,j));
        end
    end

    %% Currents in cap
    Icap = zeros(1, Nx-1);
    for j = 1:Nx-1
        Icap(j) = (Vcap(j) - Vcap(j+1)) / Rcap;
    end

    %% Currents in tapes
    Itape = zeros(Nt, Nx-1);
    for i = 1:Nt
        for j = 1:Nx-1
            Itape(i,j) = (Vtape(i,j) - Vtape(i,j+1)) / Rtape;
        end
    end

    %% Interface current from cap into each tape at each station
    Iinterface = zeros(Nt, Nx);
    for i = 1:Nt
        for j = 1:Nx
            Iinterface(i,j) = (Vcap(j) - Vtape(i,j)) / Rinterface;
        end
    end

    %% Total current transferred into all tapes along length
    % Current in all tapes after each segment
    ItapeTotal = sum(Itape, 1);
    transferFraction = ItapeTotal / stack.I0;

    CTL = findCTL(x(1:end-1), transferFraction, criterion);

    %% Store
    result.x = x;
    result.xCurrent = x(1:end-1);

    result.Vcap = Vcap;
    result.Vtape = Vtape;

    result.Icap = Icap;
    result.Itape = Itape;
    result.Iinterface = Iinterface;
    result.ItapeTotal = ItapeTotal;
    result.transferFraction = transferFraction;

    result.Rcap = Rcap;
    result.Rtape = Rtape;
    result.Rinterface = Rinterface;
    result.Rb_solder = Rb_solder;
    result.Rb_edge_eff = Rb_edge_eff;
    result.Rb_used = Rb_used;
    result.Aedge = Aedge;

    result.CTL = CTL;
    result.I0 = stack.I0;
end


function G = addResistor(G, n1, n2, R)

    g = 1 / R;

    G(n1,n1) = G(n1,n1) + g;
    G(n2,n2) = G(n2,n2) + g;
    G(n1,n2) = G(n1,n2) - g;
    G(n2,n1) = G(n2,n1) - g;
end


function Rb = rbFromKnownCTL(rhoMatrix, hMatrix, CTL, criterion)
    alpha = (-log(1 - criterion) / CTL)^2;
    Rb = rhoMatrix / (alpha * hMatrix);
end


function printCTLResult(name, Rb, CTL)
    fprintf('%s:\n', name);
    fprintf('  Rb  = %.3e Ohm.m^2\n', Rb);
    fprintf('  Rb  = %.3f microOhm.mm^2\n', Rb / 1e-12);
    fprintf('  CTL = %.3f mm\n', CTL * 1e3);
end


function CTL = findCTL(x, y, criterion)

    idx = find(y >= criterion, 1, 'first');

    if isempty(idx)
        CTL = inf;
        return;
    end

    if idx == 1
        CTL = x(1);
        return;
    end

    x1 = x(idx-1);
    x2 = x(idx);
    y1 = y(idx-1);
    y2 = y(idx);

    CTL = x1 + (criterion - y1) * (x2 - x1) / (y2 - y1);
end


function plotStackTransfer(result, criterion)

    figure;
    plot(result.xCurrent*1e3, result.transferFraction, 'LineWidth', 2);
    grid on; box on;
    yline(criterion, '--', sprintf('%.0f%% criterion', criterion*100), ...
        'LineWidth', 1.5);

    xlabel('Length from copper cap current entry [mm]');
    ylabel('Total current in HTS tapes / I_0');
    title('Copper Cap to Parallel HTS Tape Edge Transfer');
end


function plotTapeCurrents(result)

    figure;
    plot(result.xCurrent*1e3, result.Itape', 'LineWidth', 1.0);
    grid on; box on;

    xlabel('Length from copper cap current entry [mm]');
    ylabel('Current per tape [A]');
    title('Current in Each Tape Along Length');
end


function plotCapCurrent(result)

    figure;
    plot(result.xCurrent*1e3, result.Icap, 'LineWidth', 2);
    grid on; box on;

    xlabel('Length from copper cap current entry [mm]');
    ylabel('Current remaining in copper cap [A]');
    title('Copper Cap Current Decay Along Length');
end