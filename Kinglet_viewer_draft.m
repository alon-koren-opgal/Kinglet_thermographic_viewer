close all
close('all', 'force')
clear all
clc    

object1 = imaqfind;
object2 = instrfind;
delete(object1);
delete(object2);

[VidObj, settings, connection, UutComHandle, connection_flag] = connect;
ser = serial('COM3', 'BaudRate', 115200);  % open serial port
fopen(ser);

B = 4360;
TzeroK = 273;
grab_path = 'C:\Users\alon.k\OneDrive - OPGAL OPTRONIC INDUSTRIES LTD\Documents\Opgal\MATLAB\Kinglet thermographic calibration\grab calibration data'   ;
    
offset_file = dir(fullfile('offset', '*.mat')); 
offset_path = fullfile(offset_file.folder, offset_file.name);
offset_with_footer = load(offset_path);
offset = offset_with_footer.im_with_footer(1:end-1,:);

load('Rbb.mat', 'Rbb');
load('Rlens.mat', 'Rlens');
load('Err.mat', 'Err');
load('BadPixels.mat', 'BadPixels');

Tint = set_integration(VidObj, UutComHandle, 'AUTO_INTEGRATION');

points = [50, 50;                 % Top-left corner
          150, 150;          
          640-50, 50;              % Top-right corner
          640-150, 150;              
          640-50, 512-50;         % Bottom-right corner
          640-150, 512-150;         
          50, 512-50;             % Bottom-left corner
          150, 512-150;             
          640/2, 512/2]; % Center

fig = figure('Name', 'Thermal Image Viewer', 'Position', [100, 100, 800, 600], 'CloseRequestFcn', @(src, event) stopProgram(src, VidObj, UutComHandle, ser));

% Initialize NUC correction storage (empty means no correction applied)
setappdata(fig, 'thermometry_error', []);

% Add 1-point NUC button
btn_nuc = uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', '1 Point NUC', ...
    'Position', [10, 10, 120, 30]);

% Add status text for NUC progress display
status_text = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', '', ...
    'Position', [140, 10, 300, 25], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.2 0.4 0.8], ...
    'BackgroundColor', get(fig, 'Color'));

% Set button callback with status_text handle
set(btn_nuc, 'Callback', @(src, event) performOnePointNUC(src, status_text, VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK));
       
while ishandle(fig)    
    try
        iTicks = Tint / (25e-9);
        im = getsnapshot(VidObj);
        im = double(im);    
        Tfpa = read_fpa_temp(UutComHandle);
        for thermistor = 0:2
            fwrite(ser, thermistor, 'uint8');

            % Read the integer from the UART
            X = fread(ser, 4, 'uint8');
            little_intx = typecast(uint8(X), 'uint32');
            if thermistor == 0, Torange = num2str(little_intx); end
            if thermistor == 1, Tgreen = num2str(little_intx); end
            if thermistor == 2, Tyellow = num2str(little_intx); end
        end

        Tlens = str2double(Tgreen)/10000 + TzeroK; 
        b = Rlens./exp(B/Tlens);  
        NUC_Opix = b + Err;         

        % Per pix calculation
        Ud = (im - offset)/iTicks;         
        Therm_im = B./log(Rbb./(Ud - NUC_Opix)) - TzeroK;% .* (Ud > NUC_Opix);
        Therm_im = BPR_function_version_1(512,640,0 == BadPixels,Therm_im);
        
        % Apply 1-point NUC correction if available
        thermometry_error = getappdata(fig, 'thermometry_error');
        if ~isempty(thermometry_error) && size(thermometry_error, 1) == size(Therm_im, 1) && size(thermometry_error, 2) == size(Therm_im, 2)
            Therm_im = Therm_im - thermometry_error;
        end

        % Display Therm_im in a window
        imshow(Therm_im, []);
%         imshow(Therm_im, [], 'DisplayRange', [25, 35]);
        drawnow;
        % Display the values of the points
        for i = 1:size(points, 1)
            x = points(i, 1);
            y = points(i, 2);
            value = sprintf('%.2f', Therm_im(y, x)); % Display value with two decimal places
            text(x, y, value, 'Color', 'red', 'FontSize', 10);
        end
    catch ME
        % If it's just a communication hiccup, try to continue
       if contains(ME.message, 'Detector temperature read failed') || ...
          contains(ME.message, 'read failed')
           fprintf('Warning: %s - retrying...\n', ME.message);
           continue;  % Skip this iteration and try again
       end
       
       fprintf('Error: %s\n', ME.message);
       if ~isempty(ME.stack)
           fprintf('In: %s (line %d)\n', ME.stack(1).name, ME.stack(1).line);
       end
       error('Program terminated by user');
    end
end

function stopProgram(fig, VidObj, UutComHandle, ser)
    % Close the figure window
    delete(fig);
    fclose(ser);
    delete(ser);
    
    % Close other resources
    if ~isempty(VidObj)
        stop(VidObj);
        delete(VidObj);
    end

    if ~isempty(UutComHandle)
        fclose(UutComHandle); 
        delete(UutComHandle);
    end

    object1 = imaqfind;
    object2 = instrfind;
    delete(object1);
    delete(object2);

    
    close all
    clear all
    clc
    fclose('all');
    error('Program terminated by user');
end

function performOnePointNUC(btn_handle, status_text, VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK)
    % Callback function for 1-point NUC button
    % This function performs the 1-point NUC calibration and stores the correction
    
    fig = ancestor(btn_handle, 'figure');
    
    % Disable button during calibration
    set(btn_handle, 'Enable', 'off');
    drawnow;
    
    try
        % Perform 1-point NUC calibration (status updates shown via status_text)
        [thermometry_error, median_temperature, ~] = collect_1point_nuc_radiometry(...
            VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, ...
            30, 3, B, TzeroK, status_text);
        
        if isempty(thermometry_error)
            % NUC failed - show message briefly, then continue
            set(status_text, 'String', 'NUC failed: Use uniform surface', 'ForegroundColor', [0.8 0.2 0.2]);
            set(btn_handle, 'Enable', 'on');
            
            % Clear the error message after 3 seconds
            t = timer('StartDelay', 3, 'TimerFcn', @(~,~) set(status_text, 'String', '', 'ForegroundColor', [0.2 0.4 0.8]));
            start(t);
            return;  % Don't store anything, keep previous state
        end

        % NUC succeeded - store and apply
        setappdata(fig, 'thermometry_error', thermometry_error);
        
        % Store the correction in figure appdata
        setappdata(fig, 'thermometry_error', thermometry_error);
        
        % Flush communication buffers to prevent issues when main loop resumes
        if ~isempty(UutComHandle)
            flushinput(UutComHandle);
            flushoutput(UutComHandle);
        end
        
        % Brief pause to let communication settle before main loop resumes
        pause(0.1);
        
        % Clear status and re-enable button
        set(status_text, 'String', '');
        set(btn_handle, 'Enable', 'on');
        
        fprintf('1-point NUC correction applied. Median temperature: %.2f °C\n', median_temperature);
        
    catch ME
        % Re-enable button and clear status on error
        set(btn_handle, 'Enable', 'on');
        set(status_text, 'String', '');
        fprintf('Error during 1-point NUC calibration: %s\n', ME.message);
        rethrow(ME);
    end
end