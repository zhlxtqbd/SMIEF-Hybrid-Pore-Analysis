clear; close all; clc;

%% ================================================================
%  SMIEF hybrid pore analysis - standalone research code
%  Based on the original SMIEF hybrid standard-fast implementation.
%  Requires MATLAB and Image Processing Toolbox.
%  Search parameters below are editable; example settings are not a
%  verified record of the parameters used for every manuscript image.
%  Ellipses and Circles worksheets contain the primary geometric data.
%  Summary and distribution plots are exploratory outputs of the original
%  implementation, not a complete implementation of manuscript post-processing.
%  Sequential Maximal Inscribed Ellipse-Circle Filling
%
%  Stage 1: maximal digital ellipse filling
%  Stage 2: fast maximal digital circle filling
%  Stage 3: residual pixels assigned to r = 0.5 pixel minimum circles
%
%  Outputs:
%  1. Ellipse-dominated filling result
%  2. Hybrid area partition map
%  3. Local enlarged coexistence view
%  4. Cumulative coverage curve
%  5. Area contribution bar chart
%  6. Aspect-ratio distribution
%  7. Orientation distribution
%  8. Equivalent pore-radius distribution
%
%  poreMask = true means pore space.
%% ================================================================

%% -------------------- 1. Input settings -------------------------
scriptDir = fileparts(mfilename('fullpath'));
if isempty(scriptDir), scriptDir = pwd; end
% Set an absolute path or a path relative to this script.
% If the example file is absent, choose an input image interactively.
imageFile = fullfile(scriptDir, 'example_binary_image.tif');
if ~isfile(imageFile)
    [fileName, folderName] = uigetfile({'*.tif;*.tiff;*.png;*.jpg;*.jpeg;*.bmp', ...
        'Image files'}, 'Select a binary pore image');
    if isequal(fileName, 0), return; end
    imageFile = fullfile(folderName, fileName);
end

% If pore space is white, use true.
% If pore space is black, use false.
poreIsWhite = true;

% Pixel size. Use 1 if only pixel-based results are needed.
pixelSize = 1.0;

% Threshold setting
useManualThreshold = false;
manualThreshold = 128;

% Remove tiny isolated pore noise before filling.
% Set to 0 if no removal is needed.
minPoreObjectArea = 0;

% Output folder
[~, imageName] = fileparts(imageFile);
outDir = fullfile(scriptDir, 'SMIEF_outputs', ...
    [imageName '_' datestr(now, 'yyyymmdd_HHMMSSFFF')]);
if ~exist(outDir, 'dir')
    mkdir(outDir);
end

%% -------------------- 2. Ellipse filling parameters --------------
ellipseParam.bMin = 2.0;                 % minimum semi-minor axis, pixel
% Example search grid spanning near-circular and elongated elements.
% Replace this grid with the actual settings for a specific published run.
% The original saved script used [1.50 2.00 2.50 3.00].
% The shape classification threshold (1.5) is distinct from the search limit.
ellipseParam.lambdaMin = 1.10;           % minimum SEARCH aspect ratio
ellipseParam.lambdaList = [1.10 1.20 1.25 1.50 2.00 2.50 3.00 3.50 4.00 4.50 5.00 5.50 6.00];
ellipseParam.thetaList = 0:10:170;       % degree
ellipseParam.bStep = 0.50;

ellipseParam.maxIter = 10000;
ellipseParam.maxCentersPerIter = 500;

ellipseParam.aMax = inf;
ellipseParam.bMax = inf;

ellipseParam.verbose = true;

%% -------------------- 3. Circle filling parameters ---------------
% Circle filling is used to fill residual pore space after ellipse filling.
% To avoid slow small-pore iterations, circles with r < rMin are left to Stage 3.
circleParam.rMin = 1.5;
circleParam.maxIter = 10000;
circleParam.rMax = inf;
circleParam.verbose = true;

%% -------------------- 4. Read and segment image ------------------
I0 = imread(imageFile);

if ndims(I0) > 2
    Igray = rgb2gray(I0);
else
    Igray = I0;
end

% Convert grayscale data to uint8 without truncating higher bit depths.
% Preserve binary foreground/background labels independently of bit depth.
if numel(unique(Igray(:))) <= 2 && numel(unique(Igray(:))) == 2
    Igray = uint8(255 * double(Igray == max(Igray(:))));
elseif islogical(Igray)
    Igray = uint8(255 * double(Igray));
else
    Igray = im2uint8(Igray);
end

if useManualThreshold
    BW = Igray >= manualThreshold;
else
    if numel(unique(Igray(:))) <= 2
        BW = logical(Igray);
    else
        level = graythresh(Igray);
        if exist('imbinarize', 'file') == 2
            BW = imbinarize(Igray, level);
        else
            BW = Igray >= uint8(level * 255);
        end
    end
end

if poreIsWhite
    poreMask = BW;
else
    poreMask = ~BW;
end

poreMask = logical(poreMask);

if minPoreObjectArea > 0
    poreMask = bwareaopen(poreMask, minPoreObjectArea);
end

totalPoreArea = nnz(poreMask);
if totalPoreArea == 0
    error('No pore pixels detected. Check the image and poreIsWhite setting.');
end

% Save the exact binary mask and settings used in this run.
imwrite(poreMask, fullfile(outDir, 'input_pore_mask.tif'));
save(fullfile(outDir, 'run_settings.mat'), 'imageFile', 'pixelSize', ...
    'poreIsWhite', 'useManualThreshold', 'manualThreshold', ...
    'minPoreObjectArea', 'ellipseParam', 'circleParam');

fprintf('\nTotal pore area = %d pixels\n', totalPoreArea);

%% -------------------- 5. Hybrid filling --------------------------
result = runHybridEllipseCircleFilling( ...
    poreMask, ellipseParam, circleParam, pixelSize);

%% -------------------- 6. Export tables ---------------------------
% Check digital area accounting; the search and acceptance rules are unchanged.
assert(isequal(result.fillLabel > 0, poreMask), 'Pore reconstruction failed.');
assert(sum(result.ellipseTable.area) + sum(result.circleTable.area) == totalPoreArea, ...
    'Element areas do not match the input pore area.');
save(fullfile(outDir, 'SMIEF_result.mat'), 'result', 'poreMask');
outXlsx = fullfile(outDir, 'SMIEF_hybrid_filling_results.xlsx');

writetable(result.ellipseTable, outXlsx, 'Sheet', 'Ellipses');
writetable(result.circleTable, outXlsx, 'Sheet', 'Circles');

writetable(result.summaryTable, outXlsx, 'Sheet', 'Summary');
writetable(result.areaContributionTable, outXlsx, 'Sheet', 'AreaContribution');
writetable(result.coverageCurveTable, outXlsx, 'Sheet', 'CoverageCurve');
writetable(result.lambdaDistributionTable, outXlsx, 'Sheet', 'LambdaDistribution');
writetable(result.orientationDistributionTable, outXlsx, 'Sheet', 'OrientationDistribution');
writetable(result.eqRadiusDistributionTable, outXlsx, 'Sheet', 'EqRadiusDistribution');

fprintf('\nTables exported to: %s\n', outXlsx);

%% -------------------- 7. Plot and save figures -------------------
makeAllFigures(poreMask, result, outDir);

fprintf('\nAll figures saved to folder: %s\n', outDir);
fprintf('\nFinished.\n');


%% =================================================================
%                         Local functions
%% =================================================================

function result = runHybridEllipseCircleFilling(poreMask, ellipseParam, circleParam, pixelSize)

    if nargin < 4
        pixelSize = 1.0;
    end

    totalPoreArea = nnz(poreMask);
    residualMask = poreMask;

    fillLabel = zeros(size(poreMask), 'uint8');

    ellipseList = struct([]);
    circleList  = struct([]);

    %% ---------------- Stage 1: ellipse filling --------------------
    fprintf('\n---------- Running sequential ellipse filling ----------\n');

    for iter = 1:ellipseParam.maxIter

        best = findBestDigitalEllipse(residualMask, ellipseParam);

        if isempty(best)
            fprintf('Ellipse iter %d: no valid ellipse. Switch to circle filling.\n', iter);
            break;
        end

        best.id = iter;
        best.coverage = (totalPoreArea - nnz(residualMask) + best.area) / totalPoreArea;

        residualMask(best.idx) = false;
        fillLabel(best.idx) = 1;

        rec = rmfield(best, 'idx');
        ellipseList = appendStruct(ellipseList, rec);

        if ellipseParam.verbose && (iter <= 10 || mod(iter, 10) == 0)
            fprintf('Ellipse iter %d: coverage = %.2f%%, a = %.2f, b = %.2f, lambda = %.2f, theta = %.1f, area = %d\n', ...
                iter, 100*best.coverage, best.a, best.b, best.lambda, best.theta, best.area);
        end

        if nnz(residualMask) == 0
            fprintf('Ellipse filling has filled all pore pixels.\n');
            break;
        end
    end

    ellipseCoverage = (totalPoreArea - nnz(residualMask)) / totalPoreArea;

    fprintf('Ellipse filling finished. Number of ellipses: %d\n', numel(ellipseList));
    fprintf('Ellipse coverage: %.2f%%\n', 100*ellipseCoverage);

    %% ---------------- Stage 2: fast circle filling ----------------
    fprintf('\n---------- Running fast sequential circle filling on residual pore space ----------\n');

    circleStartResidualArea = nnz(residualMask);

    for iter = 1:circleParam.maxIter

        if nnz(residualMask) == 0
            fprintf('Circle filling has filled all residual pore pixels.\n');
            break;
        end

        best = findBestDigitalCircleFast(residualMask, circleParam);

        if isempty(best)
            fprintf('Circle iter %d: no circle with r >= %.2f. Switch to residual-pixel assignment.\n', ...
                iter, circleParam.rMin);
            break;
        end

        best.id = iter;
        best.coverageTotal = (totalPoreArea - nnz(residualMask) + best.area) / totalPoreArea;
        best.coverageCircleStage = (circleStartResidualArea - nnz(residualMask) + best.area) / max(circleStartResidualArea, 1);

        residualMask(best.idx) = false;
        fillLabel(best.idx) = 2;

        rec = rmfield(best, 'idx');
        circleList = appendStruct(circleList, rec);

        if circleParam.verbose && (iter <= 10 || mod(iter, 20) == 0)
            fprintf('Circle iter %d: total coverage = %.2f%%, r = %.2f, area = %d\n', ...
                iter, 100*best.coverageTotal, best.r, best.area);
        end
    end

    fprintf('Effective circle filling finished. Number of circles with r >= %.2f: %d\n', ...
        circleParam.rMin, numel(circleList));
    fprintf('Coverage before residual-pixel assignment: %.2f%%\n', ...
        100 * nnz(fillLabel > 0) / totalPoreArea);

    %% ---------------- Convert circle list before Stage 3 ----------
    if isempty(circleList)
        circleTable = emptyCircleTable();
    else
        circleTable = struct2table(circleList);
    end

    %% ---------------- Stage 3: residual-pixel assignment ----------
    % All remaining pore pixels are assigned to minimum digital circles.
    % Here r = 0.5 pixel corresponds to a one-pixel digital circle.
    finalResidualArea = nnz(residualMask);

    if finalResidualArea > 0

        fprintf('\nResidual pixels remain: %d. Assigning them to minimum digital circles with diameter = 1 pixel, r = 0.5.\n', finalResidualArea);

        [rr, cc] = find(residualMask);
        nRes = numel(rr);

        filledBeforeStage3 = nnz(fillLabel > 0);

        residualIds = (height(circleTable) + 1 : height(circleTable) + nRes)';
        residualCoverage = (filledBeforeStage3 + (1:nRes)') / totalPoreArea;

        residualCircleTable = table( ...
            double(residualIds), ...
            double(cc(:)), ...
            double(rr(:)), ...
            0.5 * ones(nRes, 1), ...
            repmat({'pixel-residual'}, nRes, 1), ...
            ones(nRes, 1), ...
            residualCoverage, ...
            NaN(nRes, 1), ...
            'VariableNames', {'id','cx','cy','r','centerType','area','coverageTotal','coverageCircleStage'} ...
            );

        circleTable = [circleTable; residualCircleTable(:, circleTable.Properties.VariableNames)];

        fillLabel(residualMask) = 3;
        residualMask(:) = false;

        fprintf('Residual-pixel assignment finished. Added %d minimum digital circles.\n', nRes);
    end

    %% ---------------- Convert ellipse list ------------------------
    if isempty(ellipseList)
        ellipseTable = emptyEllipseTable();
    else
        ellipseTable = struct2table(ellipseList);
    end

    %% ---------------- Add physical dimensions ---------------------
    if height(ellipseTable) > 0
        ellipseTable.a_physical = ellipseTable.a * pixelSize;
        ellipseTable.b_physical = ellipseTable.b * pixelSize;
        ellipseTable.req = sqrt(ellipseTable.a .* ellipseTable.b);
        ellipseTable.req_physical = ellipseTable.req * pixelSize;
    end

    if height(circleTable) > 0
        circleTable.r_physical = circleTable.r * pixelSize;
        circleTable.req = circleTable.r;
        circleTable.req_physical = circleTable.r_physical;
    end

    %% ---------------- Indices and summary -------------------------
    finalCoverage = nnz(fillLabel > 0) / totalPoreArea;

    ellipseIndex = calcEllipseIndex(ellipseTable, totalPoreArea);
    circleIndex  = calcCircleIndex(circleTable, totalPoreArea);

    areaEllipse = sum(ellipseTable.area);
    if height(circleTable) > 0
        areaEffectiveCircle = sum(circleTable.area(circleTable.r > 0.5));
        areaResidualCircle  = sum(circleTable.area(abs(circleTable.r - 0.5) < 1e-12));
    else
        areaEffectiveCircle = 0;
        areaResidualCircle = 0;
    end

    areaContributionTable = table( ...
        {'Ellipse'; 'Effective circle'; 'Minimum circle residual'}, ...
        [areaEllipse; areaEffectiveCircle; areaResidualCircle], ...
        100 * [areaEllipse; areaEffectiveCircle; areaResidualCircle] / totalPoreArea, ...
        'VariableNames', {'ElementType','Area_pixels','AreaFraction_percent'} ...
        );

    coverageCurveTable = makeCoverageCurveTable(ellipseTable, circleTable);

    lambdaDistributionTable = makeLambdaDistributionTable(ellipseTable);
    orientationDistributionTable = makeOrientationDistributionTable(ellipseTable);
    eqRadiusDistributionTable = makeEqRadiusDistributionTable(ellipseTable, circleTable);

    summaryName = {
        'Total pore area';
        'Number of ellipses';
        'Number of effective circles';
        'Number of minimum residual circles';
        'Ellipse coverage';
        'Effective circle coverage';
        'Minimum circle residual coverage';
        'Final coverage';
        'Mean semi-major axis a';
        'Mean semi-minor axis b';
        'Mean aspect ratio lambda';
        'Area-weighted aspect ratio lambda';
        'Ellipse orientation index';
        'Mean ellipse orientation theta';
        'Mean circle radius';
        'Area-weighted circle radius';
        'Elliptical contribution index ECI';
        'Anisotropic pore-area fraction APAF'
        };

    numEffectiveCircles = sum(circleTable.r > 0.5);
    numResidualCircles = sum(abs(circleTable.r - 0.5) < 1e-12);

    ECI = areaEllipse / totalPoreArea;
    APAF = sum(ellipseTable.area(ellipseTable.lambda >= ellipseIndex.lambdaCritical)) / totalPoreArea;

    summaryValue = [
        totalPoreArea;
        height(ellipseTable);
        numEffectiveCircles;
        numResidualCircles;
        areaEllipse / totalPoreArea;
        areaEffectiveCircle / totalPoreArea;
        areaResidualCircle / totalPoreArea;
        finalCoverage;
        ellipseIndex.meanA;
        ellipseIndex.meanB;
        ellipseIndex.meanLambda;
        ellipseIndex.areaWeightedLambda;
        ellipseIndex.orientationIndex;
        ellipseIndex.meanTheta;
        circleIndex.meanR;
        circleIndex.areaWeightedR;
        ECI;
        APAF
        ];

    summaryTable = table(summaryName, summaryValue);

    fprintf('\n==================== Final summary ====================\n');
    fprintf('Total pore area                 = %d pixels\n', totalPoreArea);
    fprintf('Number of ellipses              = %d\n', height(ellipseTable));
    fprintf('Number of effective circles     = %d\n', numEffectiveCircles);
    fprintf('Number of residual circles      = %d\n', numResidualCircles);
    fprintf('Ellipse coverage                = %.2f%%\n', 100*areaEllipse/totalPoreArea);
    fprintf('Effective circle coverage       = %.2f%%\n', 100*areaEffectiveCircle/totalPoreArea);
    fprintf('Minimum circle residual         = %.2f%%\n', 100*areaResidualCircle/totalPoreArea);
    fprintf('Final total coverage            = %.2f%%\n', 100*finalCoverage);
    fprintf('Mean lambda                     = %.3f\n', ellipseIndex.meanLambda);
    fprintf('Area-weighted lambda            = %.3f\n', ellipseIndex.areaWeightedLambda);
    fprintf('Ellipse orientation index       = %.3f\n', ellipseIndex.orientationIndex);
    fprintf('Mean ellipse theta              = %.2f degree\n', ellipseIndex.meanTheta);
    fprintf('ECI                             = %.3f\n', ECI);
    fprintf('APAF                            = %.3f\n', APAF);
    fprintf('=======================================================\n');

    result = struct();
    result.ellipseTable = ellipseTable;
    result.circleTable = circleTable;
    result.summaryTable = summaryTable;
    result.areaContributionTable = areaContributionTable;
    result.coverageCurveTable = coverageCurveTable;
    result.lambdaDistributionTable = lambdaDistributionTable;
    result.orientationDistributionTable = orientationDistributionTable;
    result.eqRadiusDistributionTable = eqRadiusDistributionTable;
    result.fillLabel = fillLabel;
    result.finalResidualMask = residualMask;
end


function best = findBestDigitalEllipse(residualMask, p)

    best = [];

    if ~any(residualMask(:))
        return;
    end

    [nr, nc] = size(residualMask);

    D = distanceTransformInsideImage(residualMask);

    candidateIdx = getCandidatePixelCenters(residualMask, D, p.bMin, p.maxCentersPerIter);

    if isempty(candidateIdx)
        return;
    end

    bestArea = 0;

    lambdaList = sort(p.lambdaList(:)', 'descend');

    for ii = 1:numel(candidateIdx)

        [cy, cx] = ind2sub([nr, nc], candidateIdx(ii));

        localBMax = min([D(cy, cx), p.bMax]);

        if localBMax < p.bMin
            continue;
        end

        bList = localBMax:-p.bStep:p.bMin;

        for ib = 1:numel(bList)

            b = bList(ib);

            maxPossibleArea = pi * b * max(lambdaList) * b;

            if maxPossibleArea <= bestArea
                continue;
            end

            for il = 1:numel(lambdaList)

                lambda = lambdaList(il);

                if lambda < p.lambdaMin
                    continue;
                end

                a = lambda * b;

                if a > p.aMax
                    continue;
                end

                if pi * a * b <= bestArea
                    continue;
                end

                for it = 1:numel(p.thetaList)

                    theta = p.thetaList(it);

                    [idx, area] = digitalEllipsePixels([nr, nc], cx, cy, a, b, theta);

                    if isempty(idx) || area <= bestArea
                        continue;
                    end

                    if all(residualMask(idx))

                        bestArea = area;

                        best = struct();
                        best.cx = double(cx);
                        best.cy = double(cy);
                        best.a = double(a);
                        best.b = double(b);
                        best.lambda = double(lambda);
                        best.theta = double(theta);
                        best.area = double(area);
                        best.idx = idx;
                    end
                end
            end
        end
    end

    if isempty(best)
        return;
    end

    if best.b < p.bMin || best.lambda < p.lambdaMin
        best = [];
    end
end


function best = findBestDigitalCircleFast(residualMask, p)

    best = [];

    if ~any(residualMask(:))
        return;
    end

    [nr, nc] = size(residualMask);

    D = distanceTransformInsideImage(residualMask);

    [Dmax, linearIdx] = max(D(:));

    if Dmax < p.rMin
        return;
    end

    [cy, cx] = ind2sub([nr, nc], linearIdx);

    rReport = min(Dmax, p.rMax);
    rEff = max(rReport - 1e-9, 0);

    [idx, area] = digitalCirclePixels([nr, nc], cx, cy, rEff);

    if isempty(idx) || area <= 0
        return;
    end

    while ~all(residualMask(idx)) && rEff > p.rMin
        rEff = rEff - 0.1;
        rReport = rEff;
        [idx, area] = digitalCirclePixels([nr, nc], cx, cy, rEff);

        if isempty(idx) || area <= 0
            return;
        end
    end

    if ~all(residualMask(idx))
        return;
    end

    best = struct();
    best.cx = double(cx);
    best.cy = double(cy);
    best.r = double(rReport);
    best.centerType = 'distance-max';
    best.area = double(area);
    best.idx = idx;
end


function D = distanceTransformInsideImage(mask)

    % Treat image boundary outside the field of view as solid.
    % This avoids overestimating distances at image edges.
    maskPad = padarray(mask, [1 1], false, 'both');
    Dpad = bwdist(~maskPad);
    D = Dpad(2:end-1, 2:end-1);
end


function candidateIdx = getCandidatePixelCenters(mask, D, minD, maxCenters)

    localMaxMask = imregionalmax(D) & mask & D >= minD;

    skelMask = getSkeletonMask(mask);

    centerMask = (localMaxMask | skelMask) & mask & D >= minD;

    candidateIdx = find(centerMask);

    if isempty(candidateIdx)

        validIdx = find(mask & D >= minD);

        if isempty(validIdx)
            candidateIdx = [];
            return;
        end

        [~, imax] = max(D(validIdx));
        candidateIdx = validIdx(imax);
        return;
    end

    [~, order] = sort(D(candidateIdx), 'descend');
    candidateIdx = candidateIdx(order);

    if isfinite(maxCenters)
        candidateIdx = candidateIdx(1:min(numel(candidateIdx), maxCenters));
    end
end


function skelMask = getSkeletonMask(mask)

    if exist('bwskel', 'file') == 2
        skelMask = bwskel(mask);
    else
        skelMask = bwmorph(mask, 'skel', Inf);
    end

    skelMask = logical(skelMask);
end


function [idx, area] = digitalEllipsePixels(sz, cx, cy, a, b, theta)

    nr = sz(1);
    nc = sz(2);

    R = ceil(max(a, b));

    xmin0 = floor(cx - R);
    xmax0 = ceil(cx + R);
    ymin0 = floor(cy - R);
    ymax0 = ceil(cy + R);

    if xmin0 < 1 || xmax0 > nc || ymin0 < 1 || ymax0 > nr
        idx = [];
        area = 0;
        return;
    end

    [X, Y] = meshgrid(xmin0:xmax0, ymin0:ymax0);

    x = X - cx;
    y = Y - cy;

    ct = cosd(theta);
    st = sind(theta);

    xr =  x .* ct + y .* st;
    yr = -x .* st + y .* ct;

    inside = (xr.^2 ./ a.^2 + yr.^2 ./ b.^2) <= 1 + 1e-12;

    if ~any(inside(:))
        idx = [];
        area = 0;
        return;
    end

    idx = sub2ind([nr, nc], Y(inside), X(inside));
    idx = idx(:);
    area = numel(idx);
end


function [idx, area] = digitalCirclePixels(sz, cx, cy, r)

    nr = sz(1);
    nc = sz(2);

    R = ceil(r);

    xmin0 = floor(cx - R);
    xmax0 = ceil(cx + R);
    ymin0 = floor(cy - R);
    ymax0 = ceil(cy + R);

    if xmin0 < 1 || xmax0 > nc || ymin0 < 1 || ymax0 > nr
        idx = [];
        area = 0;
        return;
    end

    [X, Y] = meshgrid(xmin0:xmax0, ymin0:ymax0);

    inside = ((X - cx).^2 + (Y - cy).^2) <= r.^2 + 1e-12;

    if ~any(inside(:))
        idx = [];
        area = 0;
        return;
    end

    idx = sub2ind([nr, nc], Y(inside), X(inside));
    idx = idx(:);
    area = numel(idx);
end


function ellipseIndex = calcEllipseIndex(ellipseTable, totalPoreArea)

    % Original exploratory area-weighted orientation statistic.
    % For manuscript-specific orientation descriptors, use the raw ellipse
    % table and the weighting/eligibility rules defined in the manuscript.

    ellipseIndex = struct();
    ellipseIndex.lambdaCritical = 1.5;

    if isempty(ellipseTable) || height(ellipseTable) == 0
        ellipseIndex.coverage = 0;
        ellipseIndex.meanA = NaN;
        ellipseIndex.meanB = NaN;
        ellipseIndex.meanLambda = NaN;
        ellipseIndex.areaWeightedLambda = NaN;
        ellipseIndex.orientationIndex = NaN;
        ellipseIndex.meanTheta = NaN;
        return;
    end

    a = double(ellipseTable.a(:));
    b = double(ellipseTable.b(:));
    lambda = double(ellipseTable.lambda(:));
    theta = double(ellipseTable.theta(:));
    area = double(ellipseTable.area(:));

    valid = isfinite(a) & isfinite(b) & isfinite(lambda) & ...
            isfinite(theta) & isfinite(area) & area > 0;

    a = a(valid);
    b = b(valid);
    lambda = lambda(valid);
    theta = theta(valid);
    area = area(valid);

    if isempty(area)
        ellipseIndex.coverage = 0;
        ellipseIndex.meanA = NaN;
        ellipseIndex.meanB = NaN;
        ellipseIndex.meanLambda = NaN;
        ellipseIndex.areaWeightedLambda = NaN;
        ellipseIndex.orientationIndex = NaN;
        ellipseIndex.meanTheta = NaN;
        return;
    end

    w = area ./ sum(area);

    C = sum(w .* cosd(2 .* theta));
    S = sum(w .* sind(2 .* theta));

    orientationIndex = sqrt(C.^2 + S.^2);
    meanTheta = 0.5 .* atan2d(S, C);

    if meanTheta < 0
        meanTheta = meanTheta + 180;
    end

    ellipseIndex.coverage = sum(area) / totalPoreArea;
    ellipseIndex.meanA = mean(a);
    ellipseIndex.meanB = mean(b);
    ellipseIndex.meanLambda = mean(lambda);
    ellipseIndex.areaWeightedLambda = sum(w .* lambda);
    ellipseIndex.orientationIndex = orientationIndex;
    ellipseIndex.meanTheta = meanTheta;
end


function circleIndex = calcCircleIndex(circleTable, totalPoreArea)

    circleIndex = struct();

    if isempty(circleTable) || height(circleTable) == 0
        circleIndex.coverage = 0;
        circleIndex.meanR = NaN;
        circleIndex.areaWeightedR = NaN;
        return;
    end

    r = double(circleTable.r(:));
    area = double(circleTable.area(:));

    valid = isfinite(r) & isfinite(area) & area > 0;

    r = r(valid);
    area = area(valid);

    if isempty(area)
        circleIndex.coverage = 0;
        circleIndex.meanR = NaN;
        circleIndex.areaWeightedR = NaN;
        return;
    end

    w = area ./ sum(area);

    circleIndex.coverage = sum(area) / totalPoreArea;
    circleIndex.meanR = mean(r);
    circleIndex.areaWeightedR = sum(w .* r);
end


function coverageCurveTable = makeCoverageCurveTable(ellipseTable, circleTable)

    stage = {};
    iterLocal = [];
    iterGlobal = [];
    coveragePercent = [];

    g = 0;

    for i = 1:height(ellipseTable)
        g = g + 1;
        stage{end+1,1} = 'Ellipse';
        iterLocal(end+1,1) = i;
        iterGlobal(end+1,1) = g;
        coveragePercent(end+1,1) = 100 * ellipseTable.coverage(i);
    end

    for i = 1:height(circleTable)
        g = g + 1;
        if circleTable.r(i) > 0.5
            stage{end+1,1} = 'Effective circle';
        else
            stage{end+1,1} = 'Minimum circle';
        end
        iterLocal(end+1,1) = i;
        iterGlobal(end+1,1) = g;
        coveragePercent(end+1,1) = 100 * circleTable.coverageTotal(i);
    end

    coverageCurveTable = table(iterGlobal, iterLocal, stage, coveragePercent, ...
        'VariableNames', {'GlobalIteration','LocalIteration','Stage','Coverage_percent'});
end


function T = makeLambdaDistributionTable(ellipseTable)

    edges = [1.0 1.25 1.5 2.0 2.5 3.0 4.0 6.0 inf];
    labels = {'1.0-1.25'; '1.25-1.5'; '1.5-2.0'; '2.0-2.5'; ...
        '2.5-3.0'; '3.0-4.0'; '4.0-6.0'; '>=6.0'};

    areaFraction = zeros(numel(labels),1);
    numberFraction = zeros(numel(labels),1);

    if isempty(ellipseTable) || height(ellipseTable) == 0
        T = table(labels, areaFraction, numberFraction, ...
            'VariableNames', {'LambdaClass','AreaFraction_percent','NumberFraction_percent'});
        return;
    end

    lambda = double(ellipseTable.lambda(:));
    area = double(ellipseTable.area(:));

    totalArea = sum(area);
    totalNumber = numel(lambda);

    for k = 1:numel(labels)
        if isinf(edges(k+1))
            id = lambda >= edges(k);
        else
            id = lambda >= edges(k) & lambda < edges(k+1);
        end

        areaFraction(k) = 100 * sum(area(id)) / totalArea;
        numberFraction(k) = 100 * sum(id) / totalNumber;
    end

    T = table(labels, areaFraction, numberFraction, ...
        'VariableNames', {'LambdaClass','AreaFraction_percent','NumberFraction_percent'});
end


function T = makeOrientationDistributionTable(ellipseTable)

    edges = 0:10:180;
    centers = edges(1:end-1)' + 5;
    areaFraction = zeros(numel(centers),1);
    numberFraction = zeros(numel(centers),1);

    if isempty(ellipseTable) || height(ellipseTable) == 0
        T = table(centers, areaFraction, numberFraction, ...
            'VariableNames', {'ThetaCenter_degree','AreaFraction_percent','NumberFraction_percent'});
        return;
    end

    theta = mod(double(ellipseTable.theta(:)), 180);
    area = double(ellipseTable.area(:));

    totalArea = sum(area);
    totalNumber = numel(theta);

    for k = 1:numel(centers)
        id = theta >= edges(k) & theta < edges(k+1);
        areaFraction(k) = 100 * sum(area(id)) / totalArea;
        numberFraction(k) = 100 * sum(id) / totalNumber;
    end

    T = table(centers, areaFraction, numberFraction, ...
        'VariableNames', {'ThetaCenter_degree','AreaFraction_percent','NumberFraction_percent'});
end


function T = makeEqRadiusDistributionTable(ellipseTable, circleTable)

    % Original nominal geometric radius convention (sqrt(a*b) or r).
    % Digital area-equivalent radii can be derived from the raw area column.

    rAll = [];
    areaAll = [];
    typeAll = {};

    if ~isempty(ellipseTable) && height(ellipseTable) > 0
        rE = sqrt(double(ellipseTable.a(:)) .* double(ellipseTable.b(:)));
        aE = double(ellipseTable.area(:));
        rAll = [rAll; rE];
        areaAll = [areaAll; aE];
        typeAll = [typeAll; repmat({'Ellipse'}, numel(rE), 1)];
    end

    if ~isempty(circleTable) && height(circleTable) > 0
        rC = double(circleTable.r(:));
        aC = double(circleTable.area(:));
        rAll = [rAll; rC];
        areaAll = [areaAll; aC];
        typeAll = [typeAll; repmat({'Circle'}, numel(rC), 1)];
    end

    if isempty(rAll)
        T = table();
        return;
    end

    maxR = max(rAll);
    edges = 0:1:ceil(maxR)+1;
    centers = edges(1:end-1)' + 0.5;

    areaEllipse = zeros(numel(centers),1);
    areaCircle = zeros(numel(centers),1);
    areaTotal = zeros(numel(centers),1);

    totalArea = sum(areaAll);

    for k = 1:numel(centers)
        idBin = rAll >= edges(k) & rAll < edges(k+1);

        idE = idBin & strcmp(typeAll, 'Ellipse');
        idC = idBin & strcmp(typeAll, 'Circle');

        areaEllipse(k) = 100 * sum(areaAll(idE)) / totalArea;
        areaCircle(k)  = 100 * sum(areaAll(idC)) / totalArea;
        areaTotal(k)   = 100 * sum(areaAll(idBin)) / totalArea;
    end

    T = table(centers, areaEllipse, areaCircle, areaTotal, ...
        'VariableNames', {'ReqCenter_pixel','EllipseAreaFraction_percent','CircleAreaFraction_percent','TotalAreaFraction_percent'});
end


function makeAllFigures(poreMask, result, outDir)

    ellipseTable = result.ellipseTable;
    circleTable = result.circleTable;

    %% Figure 1: original pore mask
    figure('Color','w');
    imshow(poreMask);
    title('Original pore mask');
    axis image;
    saveCurrentFigure(outDir, 'Fig01_original_pore_mask');

    %% Figure 2: ellipse-dominated filling result
    figure('Color','w');
    imshow(poreMask); hold on;
    plotEllipseCircleBoundaries(ellipseTable, circleTable, 3000, true, false, false);
    title('Ellipse-dominated filling result');
    axis image;
    saveCurrentFigure(outDir, 'Fig02_ellipse_dominated_filling');

    %% Figure 3: hybrid area partition map
    figure('Color','w');
    imagesc(result.fillLabel);
    axis image off;
    title('Hybrid area partition map');

    cmap = [
        0.05 0.05 0.05;   % 0 solid/background
        0.10 0.75 0.85;   % 1 ellipse
        0.95 0.85 0.10;   % 2 effective circle
        0.10 0.85 0.20    % 3 minimum circle residual
        ];

    colormap(cmap);
    caxis([0 3]);

    cb = colorbar;
    cb.Ticks = [0 1 2 3];
    cb.TickLabels = {'solid','ellipse','circle','min-circle'};

    saveCurrentFigure(outDir, 'Fig03_hybrid_area_partition_map');

    %% Figure 4: ellipse-circle coexistence result
    figure('Color','w');
    imshow(poreMask); hold on;
    plotEllipseCircleBoundaries(ellipseTable, circleTable, 3000, true, true, true);
    title('Sequential ellipse-circle coexistence filling result');
    axis image;
    saveCurrentFigure(outDir, 'Fig04_ellipse_circle_coexistence');

    %% Figure 5: local enlarged view
    figure('Color','w');
    imshow(poreMask); hold on;
    plotEllipseCircleBoundaries(ellipseTable, circleTable, 3000, true, true, true);
    title('Local enlarged view of ellipse-circle coexistence');
    axis image;

    if ~isempty(ellipseTable) && height(ellipseTable) > 0
        [~, imax] = max(ellipseTable.area);
        cx = ellipseTable.cx(imax);
        cy = ellipseTable.cy(imax);
        R = max(60, 3 * ellipseTable.a(imax));

        xlim([max(1, cx-R), min(size(poreMask,2), cx+R)]);
        ylim([max(1, cy-R), min(size(poreMask,1), cy+R)]);
    end

    saveCurrentFigure(outDir, 'Fig05_local_enlarged_view');

    %% Figure 6: cumulative coverage curve
    figure('Color','w');

    Tcov = result.coverageCurveTable;
    plot(Tcov.GlobalIteration, Tcov.Coverage_percent, 'k-', 'LineWidth', 1.5);
    hold on;

    idEllipse = strcmp(Tcov.Stage, 'Ellipse');
    idEffCircle = strcmp(Tcov.Stage, 'Effective circle');
    idMinCircle = strcmp(Tcov.Stage, 'Minimum circle');

    plot(Tcov.GlobalIteration(idEllipse), Tcov.Coverage_percent(idEllipse), 'o', 'MarkerSize', 3);
    plot(Tcov.GlobalIteration(idEffCircle), Tcov.Coverage_percent(idEffCircle), 's', 'MarkerSize', 3);
    plot(Tcov.GlobalIteration(idMinCircle), Tcov.Coverage_percent(idMinCircle), '.', 'MarkerSize', 5);

    xlabel('Filling iteration number');
    ylabel('Cumulative pore-area coverage (%)');
    title('Cumulative coverage during hybrid filling');
    grid on;
    ylim([0 105]);
    legend({'Total coverage','Ellipse','Effective circle','Minimum circle'}, 'Location','southeast');

    saveCurrentFigure(outDir, 'Fig06_cumulative_coverage_curve');

    %% Figure 7: area contribution
    figure('Color','w');

    Tac = result.areaContributionTable;
    bar(Tac.AreaFraction_percent);
    set(gca, 'XTick', 1:height(Tac), 'XTickLabel', Tac.ElementType);
    ylabel('Area fraction (%)');
    title('Area contribution of filling elements');
    grid on;

    for i = 1:height(Tac)
        text(i, Tac.AreaFraction_percent(i), sprintf('%.2f%%', Tac.AreaFraction_percent(i)), ...
            'HorizontalAlignment','center', 'VerticalAlignment','bottom');
    end

    saveCurrentFigure(outDir, 'Fig07_area_contribution');

    %% Figure 8: lambda distribution
    figure('Color','w');

    Tl = result.lambdaDistributionTable;
    bar(Tl.AreaFraction_percent);
    set(gca, 'XTick', 1:height(Tl), 'XTickLabel', Tl.LambdaClass);
    xlabel('Aspect ratio class, \lambda = a/b');
    ylabel('Area-weighted fraction (%)');
    title('Area-weighted aspect-ratio distribution');
    grid on;

    saveCurrentFigure(outDir, 'Fig08_aspect_ratio_distribution');

    %% Figure 9: orientation distribution
    figure('Color','w');

    To = result.orientationDistributionTable;
    bar(To.ThetaCenter_degree, To.AreaFraction_percent, 1.0);
    xlabel('Ellipse orientation, \theta (degree)');
    ylabel('Area-weighted fraction (%)');
    title('Area-weighted orientation distribution');
    xlim([0 180]);
    grid on;

    saveCurrentFigure(outDir, 'Fig09_orientation_distribution');

    %% Figure 10: equivalent pore-radius distribution
    figure('Color','w');

    Tr = result.eqRadiusDistributionTable;

    plot(Tr.ReqCenter_pixel, Tr.EllipseAreaFraction_percent, 'r-', 'LineWidth', 1.5);
    hold on;
    plot(Tr.ReqCenter_pixel, Tr.CircleAreaFraction_percent, 'b--', 'LineWidth', 1.2);
    plot(Tr.ReqCenter_pixel, Tr.TotalAreaFraction_percent, 'k-', 'LineWidth', 1.5);

    xlabel('Equivalent pore radius, r_{eq} (pixel)');
    ylabel('Area fraction (%)');
    title('Equivalent pore-radius distribution');
    legend({'Ellipse elements','Circle/minimum-circle elements','Total'}, 'Location','northeast');
    grid on;

    saveCurrentFigure(outDir, 'Fig10_equivalent_pore_radius_distribution');
end


function plotEllipseCircleBoundaries(ellipseTable, circleTable, maxPlotCircles, showEllipse, showEffectiveCircle, showResidualDots)

    if nargin < 3
        maxPlotCircles = 3000;
    end

    if nargin < 4
        showEllipse = true;
    end

    if nargin < 5
        showEffectiveCircle = true;
    end

    if nargin < 6
        showResidualDots = false;
    end

    hold on;

    if showEllipse && ~isempty(ellipseTable) && height(ellipseTable) > 0
        for i = 1:height(ellipseTable)

            cx = double(ellipseTable.cx(i));
            cy = double(ellipseTable.cy(i));
            a = double(ellipseTable.a(i));
            b = double(ellipseTable.b(i));
            theta = double(ellipseTable.theta(i));

            t = linspace(0, 2*pi, 120);

            x0 = a * cos(t);
            y0 = b * sin(t);

            ct = cosd(theta);
            st = sind(theta);

            x = cx + x0 * ct - y0 * st;
            y = cy + x0 * st + y0 * ct;

            plot(x, y, 'r-', 'LineWidth', 0.8);
        end
    end

    if ~isempty(circleTable) && height(circleTable) > 0

        rAll = double(circleTable.r(:));

        effectiveIds = find(rAll > 0.5);
        residualIds  = find(abs(rAll - 0.5) < 1e-12);

        if showEffectiveCircle

            if numel(effectiveIds) > maxPlotCircles
                effectiveIds = effectiveIds(1:maxPlotCircles);
            end

            for k = 1:numel(effectiveIds)

                i = effectiveIds(k);

                cx = double(circleTable.cx(i));
                cy = double(circleTable.cy(i));
                r = double(circleTable.r(i));

                t = linspace(0, 2*pi, 80);

                x = cx + r * cos(t);
                y = cy + r * sin(t);

                plot(x, y, 'y-', 'LineWidth', 0.6);
            end
        end

        if showResidualDots && ~isempty(residualIds)

            xRes = double(circleTable.cx(residualIds));
            yRes = double(circleTable.cy(residualIds));

            plot(xRes, yRes, 'g.', 'MarkerSize', 5);
        end
    end
end


function saveCurrentFigure(outDir, figName)

    set(gcf, 'PaperPositionMode', 'auto');
    print(gcf, fullfile(outDir, [figName, '.png']), '-dpng', '-r300');
end


function S = appendStruct(S, rec)

    if isempty(S)
        S = rec;
    else
        S(end+1) = rec;
    end
end


function T = emptyEllipseTable()

    T = table( ...
        zeros(0,1), zeros(0,1), zeros(0,1), zeros(0,1), ...
        zeros(0,1), zeros(0,1), zeros(0,1), zeros(0,1), zeros(0,1), ...
        'VariableNames', {'cx','cy','a','b','lambda','theta','area','id','coverage'} ...
        );
end


function T = emptyCircleTable()

    T = table( ...
        zeros(0,1), zeros(0,1), zeros(0,1), zeros(0,1), ...
        cell(0,1), zeros(0,1), zeros(0,1), zeros(0,1), ...
        'VariableNames', {'id','cx','cy','r','centerType','area','coverageTotal','coverageCircleStage'} ...
        );
end