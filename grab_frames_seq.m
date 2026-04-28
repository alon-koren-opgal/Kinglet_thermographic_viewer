function grab_frames_seq(VidObj, data_folderName, command, Tint, Tfpa)
frames_num = 128;
% Extract seqence conditions
splitResult = strsplit(command, ',');
bb = splitResult{2};
chamber = splitResult{3};

% Pre-allocate a 3D array based on the image size and number of frames
temp_im = getsnapshot(VidObj);
[height, width] = size(temp_im);
im_stack = zeros(height, width, frames_num);

if ~isfolder(data_folderName)
    mkdir(data_folderName);
end

for i = 1:frames_num
    im = getsnapshot(VidObj);
    im_stack(:, :, i) = double(im);    
end

% Save average image
im_avg = mean(im_stack, 3);
[rows, columns] = size(im_avg);
im_with_footer = zeros(rows + 1, columns);
im_with_footer(1:rows,:) = im_avg;
im_with_footer(rows + 1,1) = Tint;
im_with_footer(rows + 1,2) = Tfpa;
timestamp = datestr(now, 'yyyymmdd_HHMMSS');
fileName = fullfile(data_folderName, sprintf('frame_%s_%s_%s.mat', chamber, bb, timestamp));
save(fileName, 'im_with_footer');
end
