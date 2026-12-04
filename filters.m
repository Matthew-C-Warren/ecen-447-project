function [denoised, info] = filters(noisyImage, method, options)
%FILTERS Apply a Wiener-family denoising filter to a greyscale image.
%   denoised = FILTERS(noisyImage, method) denoises a double greyscale
%   image in [0,1] using one of:
%       "classical"   spatial local-statistics Wiener filter (wiener2)
%       "fourier"     global frequency-domain MMSE Wiener filter
%       "haar"        wavelet-domain empirical Wiener shrinkage (Haar)
%       "daubechies"  wavelet-domain empirical Wiener shrinkage (dbN)
%       "meyer"       wavelet-domain empirical Wiener shrinkage (discrete Meyer)
%       "shearlet"    shearlet-domain empirical Wiener shrinkage
%
%   [denoised, info] = FILTERS(...) also returns a diagnostics struct
%   (noise variance used, elapsed time, which transform engine ran, and
%   the transform's coefficient count/memory/redundancy relative to the
%   image's own pixel count).
%
%   All six methods are pure denoising filters (no deblurring/PSF).
%
%   Name-value options:
%       NoiseVariance   (default "auto") numeric, or "auto" for a blind
%                       estimate. Ignored if CleanReference is supplied.
%       CleanReference  (default []) clean image the same size as
%                       noisyImage; when supplied, noise variance is
%                       computed directly (oracle) instead of estimated.
%       WaveletLevel    (default 4) decomposition depth for haar/daubechies/meyer
%       DaubechiesOrder (default 4) one of 2, 4, 8 -> 'db2'/'db4'/'db8'
%       Neighborhood    (default [5 5]) wiener2 window for "classical"
%       NumScales       (default 3) scales for shearlet
%       ShrinkageWindow (default 7) local-variance window for empirical
%                       Wiener shrinkage (wavelet/shearlet)
%
%   Shearlet transforms require an external toolbox that is not part of
%   MATLAB:
%       shearlet    ShearLab 3D (vendored in third_party/ShearLab3Dv11,
%                   GPLv3, github.com/.../ -- see third_party/README.md)
%   There is no approximation fallback: if the method's required toolbox
%   is not found on the path, FILTERS errors immediately (same as the
%   classical/wavelet methods erroring without the Image Processing /
%   Wavelet Toolbox). See third_party/README.md for how to install it.

arguments
    noisyImage (:,:) double
    method (1,1) string {mustBeMember(method, ...
        ["classical","fourier","haar","daubechies","meyer","shearlet"])}
    options.NoiseVariance = "auto"
    options.CleanReference (:,:) double = []
    options.WaveletLevel (1,1) double {mustBeInteger, mustBePositive} = 4
    options.DaubechiesOrder (1,1) double {mustBeMember(options.DaubechiesOrder, [2 4 8])} = 4
    options.Neighborhood (1,2) double {mustBeInteger, mustBePositive} = [5 5]
    options.NumScales (1,1) double {mustBeInteger, mustBePositive} = 3
    options.ShrinkageWindow (1,1) double {mustBeInteger, mustBePositive} = 7
end

startTime = tic;
[noiseVar, varianceSource] = resolveNoiseVariance(noisyImage, options);

waveletNameUsed = "";
engineUsed = "builtin";
numCoefficients = NaN;
coeffIsComplex = false;

switch method
case "classical"
    requireFunction("wiener2", "Install the Image Processing Toolbox.");
    denoised = wiener2(noisyImage, options.Neighborhood, noiseVar);
    numCoefficients = numel(noisyImage);

case "fourier"
    denoised = fourierWienerFilter(noisyImage, noiseVar);
    numCoefficients = numel(noisyImage);
    coeffIsComplex = true;

case "haar"
    requireFunction("dwt2", "Install the Wavelet Toolbox.");
    waveletNameUsed = "haar";
    [denoised, numCoefficients] = waveletWienerFilter(noisyImage, char(waveletNameUsed), ...
        options.WaveletLevel, noiseVar, options.ShrinkageWindow);

case "daubechies"
    requireFunction("dwt2", "Install the Wavelet Toolbox.");
    waveletNameUsed = "db" + options.DaubechiesOrder;
    [denoised, numCoefficients] = waveletWienerFilter(noisyImage, char(waveletNameUsed), ...
        options.WaveletLevel, noiseVar, options.ShrinkageWindow);

case "meyer"
    requireFunction("dwt2", "Install the Wavelet Toolbox.");
    waveletNameUsed = "dmey";
    [denoised, numCoefficients] = waveletWienerFilter(noisyImage, char(waveletNameUsed), ...
        options.WaveletLevel, noiseVar, options.ShrinkageWindow);

case "shearlet"
    [denoised, subInfo] = shearletWienerFilter(noisyImage, noiseVar, options);
    engineUsed = subInfo.engine;
    numCoefficients = subInfo.numCoefficients;
end

denoised = max(0, min(1, denoised));

bytesPerCoefficient = 8 + 8 * coeffIsComplex; % real double = 8B, complex double = 16B

info = struct( ...
    "method", method, ...
    "noiseVarianceUsed", noiseVar, ...
    "noiseVarianceSource", varianceSource, ...
    "waveletName", waveletNameUsed, ...
    "engine", engineUsed, ...
    "numCoefficients", numCoefficients, ...
    "coefficientBytes", numCoefficients * bytesPerCoefficient, ...
    "redundancy", numCoefficients / numel(noisyImage), ...
    "elapsedSeconds", toc(startTime));
end

function requireFunction(name, hint)
if exist(name, "file") ~= 2 && exist(name, "builtin") ~= 5
    error("filters:missingDependency", "%s is required but not found on the path. %s", name, hint);
end
end

function [noiseVar, source] = resolveNoiseVariance(noisyImage, options)
if ~isempty(options.CleanReference)
    if ~isequal(size(options.CleanReference), size(noisyImage))
        error("filters:sizeMismatch", "CleanReference must be the same size as noisyImage.");
    end
    noiseVar = var(noisyImage(:) - options.CleanReference(:));
    source = "oracle";
    return
end

if isnumeric(options.NoiseVariance)
    noiseVar = double(options.NoiseVariance);
    source = "manual";
    return
end

if ~strcmpi(string(options.NoiseVariance), "auto")
    error("filters:badNoiseVariance", "NoiseVariance must be numeric or ""auto"".");
end

sigma = estimateNoiseStd(noisyImage);
noiseVar = sigma^2;
source = "blind";
end

function sigma = estimateNoiseStd(image)
% Donoho's robust MAD estimator on the finest-level Haar diagonal detail,
% used regardless of which wavelet the chosen filter ultimately uses.
[~, ~, ~, cD] = dwt2(image, "haar", "mode", "sym");
sigma = median(abs(cD(:))) / 0.6745;
if sigma <= 0
    sigma = std(image(:)) * 1e-3 + eps;
end
end

function out = empiricalWienerShrink(coeffs, noiseVar, windowSize)
% Local-window empirical Wiener gain: gain = varSignal / (varSignal + varNoise),
% estimated per coefficient from the local energy in a windowSize-by-windowSize
% neighborhood (not a hard/soft threshold -- this is what makes it "Wiener").
kernel = ones(windowSize) / windowSize^2;
localEnergy = conv2(coeffs.^2, kernel, "same");
varSignal = max(localEnergy - noiseVar, 0);
gain = varSignal ./ (varSignal + noiseVar + eps);
out = coeffs .* gain;
end

function out = fourierWienerFilter(noisyImage, noiseVar)
% Global frequency-domain MMSE (Wiener) filter with degradation H = 1
% (denoising only, no deblurring). Sxx is estimated from the noisy
% periodogram minus the assumed-flat noise PSD, clipped at zero.
F = fft2(noisyImage);
noisyPower = abs(F).^2 / numel(noisyImage);
signalPower = max(noisyPower - noiseVar, 0);
H = signalPower ./ (signalPower + noiseVar + eps);
out = real(ifft2(F .* H));
end

function [out, numCoefficients] = waveletWienerFilter(noisyImage, waveletName, level, noiseVar, windowSize)
% Decomposes with repeated dwt2 (not the packed wavedec2/waverec2 format)
% so each detail subband can be shrunk individually and inverted with
% idwt2, recording the exact size at every level to crop border growth
% from the symmetric extension consistently on the way back up.
maxLevel = wmaxlev(size(noisyImage), waveletName);
level = max(1, min(level, maxLevel));

sizes = cell(level + 1, 1);
sizes{1} = size(noisyImage);
cA = noisyImage;
H = cell(level, 1);
V = cell(level, 1);
D = cell(level, 1);

for lev = 1:level
    [cA, cH, cV, cD] = dwt2(cA, waveletName, "mode", "sym");
    sizes{lev + 1} = size(cA);
    H{lev} = empiricalWienerShrink(cH, noiseVar, windowSize);
    V{lev} = empiricalWienerShrink(cV, noiseVar, windowSize);
    D{lev} = empiricalWienerShrink(cD, noiseVar, windowSize);
end

numCoefficients = numel(cA);
for lev = 1:level
    numCoefficients = numCoefficients + numel(H{lev}) + numel(V{lev}) + numel(D{lev});
end

for lev = level:-1:1
    targetSize = sizes{lev};
    cA = idwt2(cA, H{lev}, V{lev}, D{lev}, waveletName, "mode", "sym");
    cA = cA(1:targetSize(1), 1:targetSize(2));
end

out = cA;
end

function [out, info] = shearletWienerFilter(noisyImage, noiseVar, options)
% Requires ShearLab 3D on the path (vendored in third_party/ShearLab3Dv11
% -- see third_party/README.md). No fallback: errors if missing.
if exist("SLgetShearletSystem2D", "file") ~= 2
    error("filters:missingDependency", ...
        "ShearLab 3D not found on the path. See third_party/README.md (shearlet section).");
end

[rows, cols] = size(noisyImage);
shearletSystem = SLgetShearletSystem2D(0, rows, cols, options.NumScales);
coeffs = SLsheardec2D(noisyImage, shearletSystem);
for k = 1:size(coeffs, 3)
    % ShearLab's own denoising demos scale the per-subband noise std by
    % shearletSystem.RMS(k); reused here for the Wiener variance (RMS^2)
    % rather than their threshold formula.
    subbandNoiseVar = noiseVar * shearletSystem.RMS(k)^2;
    coeffs(:, :, k) = empiricalWienerShrink(coeffs(:, :, k), subbandNoiseVar, options.ShrinkageWindow);
end
out = SLshearrec2D(coeffs, shearletSystem);
info = struct("engine", "ShearLab", "numCoefficients", numel(coeffs));
end
