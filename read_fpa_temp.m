function Temp_reading = read_fpa_temp(UutComHandle)
Rx=pelicanDcomunication(UutComHandle ,'DetTemp', 1);
error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
if strcmp(error_str,'FFFF')
    error('Detector temperature read failed');                
end

v = 0.0000625*hex2dec([Rx(8, :), Rx(7, :), Rx(6, :)]);
Temp_reading = 1655.2*v^5 - 6961.7*v^4 + 11235*v^3 - 8844*v^2 + 2941.5*v+77.3;