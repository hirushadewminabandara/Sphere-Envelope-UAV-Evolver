function g = uav_decode(X, cfg)
%UAV_DECODE Genome matrix (N x nGenes, one individual per row) -> geometry.
%   Every gene of the active vehicle model becomes an N x 1 field named after
%   the gene (e.g. g.radius, g.wingSpan); common derived fields are added.
%   Use uav_nodes(g, i) for the node (thruster/engine) coordinates.

names = {cfg.genes.name};
for k = 1:numel(names)
    g.(names{k}) = X(:, k);
end

g.R         = g.radius;                      % m
g.t_mm      = g.thickness;                   % mm
g.a         = g.R .* g.rx;                   % forward semi-axis, m
g.b         = g.R .* g.ry;                   % lateral semi-axis, m
g.c         = g.R .* g.rz;                   % vertical semi-axis, m
g.nNodes    = round(g.nNodes);
g.cgFrac    = [g.cgX g.cgY g.cgZ];           % fractions of a,b,c
g.cg        = g.cgFrac .* [g.a g.b g.c];     % m
if isfield(g, 'wingSpan')
    g.wingArea  = g.wingSpan.^2 ./ g.aspectRatio;   % m^2
    g.wingChord = g.wingArea ./ g.wingSpan;         % mean chord, m
end
end
