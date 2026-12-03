import { PageResult, Result, SearchKind, WeiboPost, WeiboUser } from '../model/WeiboModels';

export interface SearchRepository {
  searchUsers?(keyword: string, page: number): Promise<Result<PageResult<WeiboUser>>>;
  search(keyword: string, page: number, kind: SearchKind): Promise<Result<PageResult<WeiboPost>>>;
}
