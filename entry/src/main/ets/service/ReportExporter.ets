import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { ReportDocument, sanitizeFilePrefix } from './ReportDocument';
import { reportToText } from './ReportText';
import { renderReportImage } from './ReportImage';

export const REPORT_FORMAT_TXT: string = 'txt';
export const REPORT_FORMAT_PNG: string = 'png';

export class ReportExportResult {
  ok: boolean = false;
  cancelled: boolean = false;
  fileName: string = '';
  uri: string = '';
  message: string = '';
}

function errorText(error: Object): string {
  try {
    const message = (error as Error).message;
    if (typeof message === 'string' && message.length > 0) {
      return message;
    }
  } catch (problem) {
  }
  return '未知错误';
}

async function loadLogo(context: common.Context): Promise<image.PixelMap | null> {
  let source: image.ImageSource | null = null;
  try {
    const bytes = context.resourceManager.getMediaContentSync(
      $r('app.media.startIcon').id);
    source = image.createImageSource(bytes.buffer as ArrayBuffer);
    const pixelMap = source.createPixelMapSync();
    return pixelMap;
  } catch (error) {
    return null;
  } finally {
    if (source !== null) {
      try {
        source.release();
      } catch (error) {
      }
    }
  }
}

/**
 * Asks the system save picker for a destination, then writes the report there.
 * The picker pre-creates the file (default autoCreateEmptyFile), so the code
 * opens READ_WRITE|TRUNC and never requires storage permissions. Cancellation
 * leaves the result flagged as cancelled instead of throwing at the UI.
 */
export async function exportReportDocument(context: common.Context,
  doc: ReportDocument, format: string): Promise<ReportExportResult> {
  const result = new ReportExportResult();
  const png = format === REPORT_FORMAT_PNG;
  const extension = png ? '.png' : '.txt';
  result.fileName = sanitizeFilePrefix(doc.fileNamePrefix) + extension;

  const options = new picker.DocumentSaveOptions();
  options.newFileNames = [result.fileName];
  options.fileSuffixChoices = [png ? 'PNG|.png' : 'Text|.txt'];
  let uris: string[] = [];
  try {
    uris = await new picker.DocumentViewPicker(context).save(options);
  } catch (error) {
    result.message = errorText(error as Object);
    return result;
  }
  if (uris.length === 0) {
    result.cancelled = true;
    result.message = '已取消';
    return result;
  }
  const uri = uris[0];
  result.uri = uri;

  if (!png) {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(uri, fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, reportToText(doc));
      result.ok = true;
    } catch (error) {
      result.message = errorText(error as Object);
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (error) {
        }
      }
    }
    return result;
  }

  let logo: image.PixelMap | null = null;
  let pixelMap: image.PixelMap | null = null;
  let packer: image.ImagePacker | null = null;
  let file: fs.File | null = null;
  try {
    logo = await loadLogo(context);
    pixelMap = renderReportImage(doc, logo);
    file = fs.openSync(uri, fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    packer = image.createImagePacker();
    const packing: image.PackingOption = { format: 'image/png', quality: 100 };
    await packer.packToFile(pixelMap, file.fd, packing);
    result.ok = true;
  } catch (error) {
    result.message = errorText(error as Object);
  } finally {
    // Release in the documented order: encoder, pixel map, file, logo source.
    if (packer !== null) {
      try {
        await packer.release();
      } catch (error) {
      }
    }
    if (pixelMap !== null) {
      try {
        await pixelMap.release();
      } catch (error) {
      }
    }
    if (file !== null) {
      try {
        fs.closeSync(file);
      } catch (error) {
      }
    }
    if (logo !== null) {
      try {
        await logo.release();
      } catch (error) {
      }
    }
  }
  return result;
}
