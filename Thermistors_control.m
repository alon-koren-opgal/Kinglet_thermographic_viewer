close all
close('all', 'force')
clear all
clc    

object1 = imaqfind;
object2 = instrfind;
delete(object1);
delete(object2);
  
% ser = serial('COM3', 'BaudRate', 115200);  % open serial port
% fopen(ser);
% 
% for thermistor = 0:2
%     % Write an integer to the UART
%     fwrite(ser, thermistor, 'uint8');
%     
%     % Read the integer from the UART
%     X = fread(ser, 4, 'uint8');
%     little_intx = typecast(uint8(X), 'uint32');
%     if thermistor == 0, disp(['orange: ', num2str(little_intx)]); end
%     if thermistor == 1, disp(['green: ', num2str(little_intx)]); end
%     if thermistor == 2, disp(['yellow: ', num2str(little_intx)]); end
% end
% 
% fclose(ser);
% delete(ser);

ser = serial('COM3', 'BaudRate', 115200);  % open serial port
fopen(ser);

stop_flag = false;
while ~stop_flag
    % Write an integer to the UART
    for thermistor = 0:2
        fwrite(ser, thermistor, 'uint8');

        % Read the integer from the UART
        X = fread(ser, 4, 'uint8');
        little_intx = typecast(uint8(X), 'uint32');
        if thermistor == 0, disp(['orange: ', num2str(little_intx)]); end
        if thermistor == 1, disp(['green: ', num2str(little_intx)]); end
        if thermistor == 2, disp(['yellow: ', num2str(little_intx)]); end
    end

    pause(1);
end

fclose(ser);
delete(ser);