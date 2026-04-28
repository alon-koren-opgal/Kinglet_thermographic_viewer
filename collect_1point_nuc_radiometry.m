function [thermometry_error, median_temperature, averaged_frame] = collect_1point_nuc_radiometry(...
    VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, ...
    frames_to_collect, stabilization_wait_frames, B, TzeroK, status_text)
%COLLECT_1POINT_NUC_RADIOMETRY Collects data for 1-point NUC radiometry correction
%
% This function implements the 1-point NUC update for radiometry as described
% in ip_radiometry.c (IP_RadiometryUNUC_BPD function). It collects multiple
% frames of uniform blackbody data, averages them, calculates radiometric
% temperatures, finds the median, and computes error offsets for each pixel.
%
% Inputs:
%   VidObj              - Video object for frame capture
%   UutComHandle        - Handle for reading FPA temperature
%   ser                 - Serial port object for reading lens temperature
%   offset              - Offset calibration table (2D array)
%   Rbb                 - Blackbody radiance table (2D array)
%   Rlens               - Lens radiance table (2D array)
%   Err                 - Error table (2D array)
%   BadPixels           - Bad pixels map (2D array, same as Kinglet_viewer.m)
%   frames_to_collect   - Number of frames to average (default: 30)
%   stabilization_wait_frames - Frames to wait for stabilization (default: 3)
%   B                   - Planck constant (default: 4360)
%   TzeroK              - Zero Kelvin offset (default: 273)
%   status_text         - (Optional) UI text handle for status updates
%
% Outputs:
%   thermometry_error   - Error correction table (Tk - median) for each pixel
%   median_temperature  - Median temperature used as reference point
%   averaged_frame      - The averaged frame used for calculation
%
% Usage:
%   [thermometry_error, median_temp, avg_frame] = collect_1point_nuc_radiometry(...
%       VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, 30, 3, 4360, 273);

    % Set default parameters if not provided
    if nargin < 9 || isempty(frames_to_collect)
        frames_to_collect = 30;
    end
    if nargin < 10 || isempty(stabilization_wait_frames)
        stabilization_wait_frames = 3;
    end
    if nargin < 11 || isempty(B)
        B = 4360;
    end
    if nargin < 12 || isempty(TzeroK)
        TzeroK = 273;
    end
    if nargin < 13
        status_text = [];
    end
    
    fprintf('Starting 1-point NUC radiometry data collection...\n');
    fprintf('Frames to collect: %d\n', frames_to_collect);
    fprintf('Stabilization wait frames: %d\n', stabilization_wait_frames);
    
    % Note: Integration time should be AUTO (equivalent to C code CMD_AUTO_ITIME)    
    Tint = set_integration(VidObj, UutComHandle, 'AUTO_INTEGRATION');
    iTicks = Tint / (25e-9);
    
    fprintf('Integration time: %.2e seconds (%.0f ticks)\n', Tint, iTicks);
    
    % Wait for stabilization (equivalent to stabilization_wait_frames in C code)
    fprintf('Waiting for stabilization (%d frames)...\n', stabilization_wait_frames);
    for i = 1:stabilization_wait_frames
        getsnapshot(VidObj);  % Discard frames during stabilization (getsnapshot is blocking)
    end
    
    % Collect frames and accumulate sum (equivalent to CollectSumAndSumPow2ReadoutNormalized)
    fprintf('Collecting %d frames...\n', frames_to_collect);
    [height, width] = size(offset);
    frame_sum = zeros(height, width, 'double');
    
    for frame_idx = 1:frames_to_collect
        % Capture frame
        im = getsnapshot(VidObj);
        im = double(im);
        
        % Normalize by readouts (if needed - assuming single readout for now)
        % In C code: CollectSumAndSumPow2ReadoutNormalized normalizes by readouts
        readouts_factor = 1.0;  % Adjust if multi-readout is used
        
        % Accumulate sum
        frame_sum = frame_sum + double(im) * readouts_factor;
        
        % Update status display in real-time
        if ~isempty(status_text) && ishandle(status_text)
            set(status_text, 'String', sprintf('Collecting: %d/%d frames', frame_idx, frames_to_collect));
            drawnow;
        end
        
        % Progress indicator (console)
        if mod(frame_idx, 10) == 0
            fprintf('  Collected %d/%d frames...\n', frame_idx, frames_to_collect);
        end
        % Note: getsnapshot is blocking and naturally limits frame rate to camera max (15 fps)
    end
    
    % Calculate mean frame (equivalent to CalculateMeanPreaccumulated)
    averaged_frame = frame_sum / frames_to_collect;
    fprintf('Frame averaging complete.\n');
    
    % Read lens temperature (needed for NUC_Opix calculation)
    fprintf('Reading lens temperature...\n');
    thermistor = 1;  % Green thermistor (as in Kinglet_viewer.m)
    fwrite(ser, thermistor, 'uint8');
    X = fread(ser, 4, 'uint8');
    little_intx = typecast(uint8(X), 'uint32');
    Tgreen = num2str(little_intx);
    Tlens = str2double(Tgreen)/10000 + TzeroK;
    fprintf('Lens temperature: %.2f K (%.2f °C)\n', Tlens, Tlens - TzeroK);
    
    % Calculate NUC_Opix (lens temperature correction)
    % Equivalent to IP_Radiometry_CalculateLenseTemperatureOffset in C code
    b = Rlens ./ exp(B / Tlens);
    NUC_Opix = b + Err;
    
    % Calculate radiometric temperatures for averaged frame
    % Using the same formula as Kinglet_viewer.m
    fprintf('Calculating radiometric temperatures...\n');
    
    % Update status display
    if ~isempty(status_text) && ishandle(status_text)
        set(status_text, 'String', 'Calculating NUC...');
        drawnow;
    end
    
    Ud = (averaged_frame - offset) / iTicks;
    
    % Apply radiometry formula: Therm_im = B./log(Rbb./(Ud - NUC_Opix)) - TzeroK
    % Same as Kinglet_viewer.m line 66
    % Ensure Ud > NUC_Opix to avoid log of negative or zero
    valid_mask = (Ud - NUC_Opix) > 0;
    Therm_im = zeros(size(Ud));
    
    % Calculate temperature for valid pixels (same formula as Kinglet_viewer.m)
    Therm_im(valid_mask) = B ./ log(Rbb(valid_mask) ./ (Ud(valid_mask) - NUC_Opix(valid_mask))) - TzeroK;
    
    % Set invalid pixels to NaN
    Therm_im(~valid_mask) = NaN;
    
    % Apply BPR (Bad Pixel Replacement) - same as Kinglet_viewer.m line 67
    Therm_im = BPR_function_version_1(512, 640, 0 == BadPixels, Therm_im);
    
    % Calculate median temperature (equivalent to Median16bit in C code)
    % Use all pixels after BPR correction
    median_temperature = median(Therm_im(:));
    if isnan(median_temperature)
        fprintf('NUC failed: Invalid scene (median is NaN)\n');
        thermometry_error = [];  % Return empty to indicate failure
        averaged_frame = [];
        return;
    end
    fprintf('Median temperature: %.2f °C\n', median_temperature);
    
    % Calculate thermometry error for each pixel
    % Equivalent to: thermometry_error[i] = (float)Tk[i] - (float)median;
    thermometry_error = Therm_im - median_temperature;
    
    fprintf('1-point NUC radiometry data collection complete.\n');
    fprintf('Error range: [%.2f, %.2f] °C\n', min(thermometry_error(:)), max(thermometry_error(:)));
    fprintf('Error std: %.2f °C\n', std(thermometry_error(:)));
end

