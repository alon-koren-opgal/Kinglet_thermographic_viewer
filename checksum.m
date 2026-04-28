function checksum_value=checksum(TrData)
checksum_value=(255-mod(sum(TrData),256))+1;
