function rho = uav_isa(h)
%UAV_ISA ISA density (kg/m^3): troposphere to 11 km, isothermal stratosphere above.
T = max(288.15 - 0.0065 .* h, 216.65);
p = 101325 .* (T / 288.15).^5.25588;
hi = h > 11000;
p(hi) = 22632.1 .* exp(-(h(hi) - 11000) ./ 6341.62);
rho = p ./ (287.053 .* T);
end
