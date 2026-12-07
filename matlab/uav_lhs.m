function [X, U] = uav_lhs(n, lb, ub, seed)
%UAV_LHS Latin-hypercube sample in [lb, ub] (base MATLAB, no toolbox).
%   X = uav_lhs(n, lb, ub, seed)  -> n x numel(lb)
%   One sample per stratum in every dimension, independently permuted.
if nargin < 4 || isempty(seed), seed = 20261130; end
lb = double(lb(:)'); ub = double(ub(:)');
nv = numel(lb);
old = rng;
rng(seed, 'twister');
U = zeros(n, nv);
for j = 1:nv
    U(:, j) = ((randperm(n)' - 1) + rand(n, 1)) / n;
end
rng(old);
X = lb + U .* (ub - lb);
end
