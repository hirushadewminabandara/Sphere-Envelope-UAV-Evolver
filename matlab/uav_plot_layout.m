function uav_plot_layout(ax, layout)
%UAV_PLOT_LAYOUT Draw a fixed-wing layout (from uav_fw_layout) into axes ax.
col = struct('wing', [0.79 0.80 0.83], 'htail', [0.79 0.80 0.83], 'vtail', [0.79 0.80 0.83], ...
    'aileron', [0.85 0.35 0.15], 'flap', [0.10 0.62 0.44], 'elevator', [0.22 0.53 0.90], 'rudder', [0.84 0.32 0.51]);
hold(ax, 'on');
th = linspace(0, 2*pi, 33);
for k = 1:numel(layout.bodies)
    b = layout.bodies{k};
    X = repmat(b.x(:), 1, numel(th));
    Y = b.y0 + b.ry(:) * cos(th);
    Z = b.z0 + b.rz(:) * sin(th);
    surf(ax, X, Y, Z, 'FaceColor', [0.79 0.80 0.83], 'EdgeColor', 'none', 'FaceLighting', 'gouraud');
end
for k = 1:numel(layout.panels)
    p = layout.panels{k};
    v = p.verts;
    lift = 0;
    if ~any(strcmp(p.kind, {'wing', 'htail', 'vtail'})), lift = 0.02; end   % draw surfaces above the skin
    if strcmp(p.kind, {'rudder'}), off = [0 lift 0]; else, off = [0 0 lift]; end
    patch(ax, v(:, 1) + off(1), v(:, 2) + off(2), v(:, 3) + off(3), col.(p.kind), 'EdgeColor', [0.3 0.3 0.3]);
end
for k = 1:numel(layout.props)
    p = layout.props{k};
    patch(ax, p.center(1) * ones(size(th)), p.center(2) + p.radius * cos(th), p.center(3) + p.radius * sin(th), ...
        [0.95 0.95 0.95], 'FaceAlpha', 0.25, 'EdgeColor', [0.5 0.5 0.5]);
end
cg = layout.cg;
plot3(ax, cg(1), cg(2), cg(3), 'kp', 'MarkerSize', 14, 'MarkerFaceColor', 'y');
axis(ax, 'equal'); grid(ax, 'on'); camlight(ax); view(ax, -140, 22);
xlabel(ax, 'x fwd (m)'); ylabel(ax, 'y left (m)'); zlabel(ax, 'z (m)');
end
