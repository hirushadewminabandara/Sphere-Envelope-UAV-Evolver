function alt = uav_ceiling(margin, h)
%UAV_CEILING Highest altitude reachable from the ground where margin >= 0.
%   margin: N x H (positive = can hold that altitude), h: 1 x H uniform grid.
%   Linear interpolation between the last feasible and first infeasible point;
%   0 if infeasible at h(1), h(end) if feasible everywhere.
ok = cumprod(margin >= 0, 2);
idx = sum(ok, 2);
H = numel(h);
alt = zeros(size(idx));
mid = idx > 0 & idx < H;
lin = sub2ind(size(margin), find(mid), idx(mid));
m1 = margin(lin); m2 = margin(lin + size(margin, 1));
alt(mid) = h(idx(mid))' + (h(2) - h(1)) .* m1 ./ (m1 - m2);
alt(idx == H) = h(end);
end
